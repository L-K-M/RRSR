// Virtual gamepad for Android emulator tests (root + /dev/uinput). Looks like an Xbox 360 pad so Android
// and Godot use their known mappings. Reads commands from stdin, one per line:
//   btn <code> <0|1>    e.g. btn 304 1  (BTN_A=304 B=305 X=307 Y=308 TL=310 TR=311 START=315)
//   abs <code> <value>  e.g. abs 0 -32767 (ABS_X=0 ABS_Y=1 ABS_Z=2 LT, ABS_RZ=5 RT 0..255)
//   wait <ms>
#include <fcntl.h>
#include <linux/uinput.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static int fd;

static void emit(int type, int code, int val) {
    struct input_event ie;
    memset(&ie, 0, sizeof(ie));
    ie.type = type; ie.code = code; ie.value = val;
    write(fd, &ie, sizeof(ie));
}

static void absinfo(int code, int min, int max) {
    struct uinput_abs_setup a;
    memset(&a, 0, sizeof(a));
    a.code = code; a.absinfo.minimum = min; a.absinfo.maximum = max;
    ioctl(fd, UI_ABS_SETUP, &a);
}

int main(void) {
    fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("open /dev/uinput"); return 1; }
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    int btns[] = {BTN_A, BTN_B, BTN_X, BTN_Y, BTN_TL, BTN_TR, BTN_SELECT, BTN_START, BTN_MODE, BTN_THUMBL, BTN_THUMBR};
    for (unsigned i = 0; i < sizeof(btns) / sizeof(btns[0]); i++) ioctl(fd, UI_SET_KEYBIT, btns[i]);
    ioctl(fd, UI_SET_EVBIT, EV_ABS);
    int axes[] = {ABS_X, ABS_Y, ABS_RX, ABS_RY, ABS_Z, ABS_RZ, ABS_HAT0X, ABS_HAT0Y};
    for (unsigned i = 0; i < sizeof(axes) / sizeof(axes[0]); i++) ioctl(fd, UI_SET_ABSBIT, axes[i]);
    absinfo(ABS_X, -32768, 32767); absinfo(ABS_Y, -32768, 32767);
    absinfo(ABS_RX, -32768, 32767); absinfo(ABS_RY, -32768, 32767);
    absinfo(ABS_Z, 0, 255); absinfo(ABS_RZ, 0, 255);
    absinfo(ABS_HAT0X, -1, 1); absinfo(ABS_HAT0Y, -1, 1);
    struct uinput_setup us;
    memset(&us, 0, sizeof(us));
    us.id.bustype = BUS_USB; us.id.vendor = 0x045e; us.id.product = 0x028e; us.id.version = 0x0110;
    strcpy(us.name, "Microsoft X-Box 360 pad");
    ioctl(fd, UI_DEV_SETUP, &us);
    if (ioctl(fd, UI_DEV_CREATE) < 0) { perror("UI_DEV_CREATE"); return 1; }
    fprintf(stderr, "vpad: created\n");
    sleep(2);
    char line[128];
    while (fgets(line, sizeof line, stdin)) {
        char cmd[16]; int a = 0, b = 0;
        if (sscanf(line, "%15s %d %d", cmd, &a, &b) < 2) continue;
        if (!strcmp(cmd, "btn")) { emit(EV_KEY, a, b); emit(EV_SYN, SYN_REPORT, 0); }
        else if (!strcmp(cmd, "abs")) { emit(EV_ABS, a, b); emit(EV_SYN, SYN_REPORT, 0); }
        else if (!strcmp(cmd, "wait")) usleep(a * 1000);
    }
    sleep(1);
    ioctl(fd, UI_DEV_DESTROY);
    close(fd);
    return 0;
}
