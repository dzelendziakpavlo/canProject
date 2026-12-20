# CAN Bus Diagnostic Stand (ESP32)

A two-node CAN bus stand on ESP32 with a Flutter app for live monitoring of CAN traffic and controller error states.
Built for my Master's thesis at Lviv Polytechnic National University (2026).

## Demo

https://github.com/user-attachments/assets/37d961fb-3f77-4484-a6bb-2e8f74c0f18e

<p align="center"><em>Stand demo: normal traffic → CAN_H line broken → connection restored → analysis of the saved session.</em></p>

Normal traffic → CAN_H line broken → connection restored → analysis of the saved session.

## Hardware

| Part | Details |
|---|---|
| Nodes | 2 × ESP32 DevKit (SENDER and RECEIVER) |
| Transceivers | 2 × SN65HVD230 (3.3 V) |
| Bus | CAN 2.0, 500 kbit/s, 120 Ω termination at both ends |
| Link to the app | USB serial (460800 baud) and Bluetooth LE (GATT) |

<p align="center">
  <img width="400" alt="CAN stand: two ESP32 nodes with SN65HVD230 transceivers" src="https://github.com/user-attachments/assets/610a6638-b7b9-4968-b2be-07e037292088" />
  <br><em>Two ESP32 nodes (SENDER and RECEIVER) with SN65HVD230 transceivers on a breadboard.</em>
</p>


## How it works

- **SENDER** generates 8 periodic signals (engine RPM, vehicle speed, throttle, coolant temperature, brake pressure, steering angle, battery voltage, oil pressure; about 36 frames/s) and switchable test modes: bus overload, bitrate mismatch, RTR and 29-bit frames.
- **RECEIVER** receives frames through the ESP-IDF TWAI driver and sends controller diagnostics once per second: TEC, REC, bus error count, RX missed/overrun, controller state.
- Each frame is serialised to JSON once and sent through two independent queues (BLE and USB), so a slow channel never blocks CAN reception.
- **CAN Monitor app** (Flutter, Android and Windows): live frame monitor, network health score with alarms, silent bus vs lost link detection, session history in SQLite, export to CSV / JSON / PDF, simulation mode, EN/UA interface.

## Fault injection results

| Test | What was done | Result |
|---|---|---|
| Normal mode | 15 min over USB | 32,412 frames, zero loss |
| BLE vs USB | same stream on both channels | 99.34% of frames identical over BLE |
| Missing ACK | RECEIVER in listen-only mode | transmitter TEC 128, error-passive |
| Bitrate mismatch | SENDER 250 kbit/s, RECEIVER 500 kbit/s | RECEIVER REC 128, error-passive |
| CAN_H broken | wire disconnected during traffic | silent bus detected, diagnostics keep arriving |
| Overload | SENDER without delays | USB serial is the bottleneck (~591 frames/s) |

## Repository structure

```
arduino/sender_can/     SENDER firmware
arduino/receiver_ble/   RECEIVER firmware
can_debug/              Flutter app (CAN Monitor)
```

## Build

- **Firmware:** Arduino IDE with the ESP32 board package; open the `.ino` file and upload to the board.
- **App:** `cd can_debug`, then `flutter pub get` and `flutter run` (Windows build needs Visual Studio with "Desktop development with C++").

## Publication

An earlier stage of this work, the software environment with simulated CAN traffic and error detection, is described in the article:
https://www.fmmit.lviv.ua/index.php/fmmit/article/view/439

The hardware stand and the fault injection tests above were developed after the article.
