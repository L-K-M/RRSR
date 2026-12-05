#!/bin/bash
# adb for this project's emulator (cr-api36 on emulator-5554 unless ADB_SERIAL is set).
exec "$HOME/Library/Android/sdk/platform-tools/adb" -s "${ADB_SERIAL:-emulator-5554}" "$@"
