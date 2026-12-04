Mic_Array
========

[![Build with Alire](https://github.com/reznikmm/mic_array/actions/workflows/alire.yml/badge.svg)](https://github.com/reznikmm/mic_array/actions/workflows/alire.yml)
[![REUSE status](https://api.reuse.software/badge/github.com/reznikmm/mic_array)](https://api.reuse.software/info/github.com/reznikmm/mic_array)

Four I2S MEMS microphones on an EMW3165 WiFi module (STM32F411 and
BCM43362). The firmware captures 24-bit samples at 16 kHz from two I2S buses
and streams them by UDP to a fixed host and port.

## Hardware

* 4 INMP411
* WiFi MCU: EMW3165 (STM32F411 with BCM43362 onboard)

### Available WiFi MCU pins:

* PA: 0-5, 7, 10-15
* PB: 0-4, 6, 8-10, 12, 13
* PC: 13

### I2S busses

* CK(4) PB13 D12 PIN 10
* WS(4) PB12 D4  PIN 13
* SD(4) PA1  D17 PIN 3

* CK(5) PB0  D16 PIN 4
* WS(5) PB1  D15 PIN 7
* SD(5) PA10 D8  PIN 14

```
    SD   WS   CK
1   PA7  PA5  PA4
         ^^^  ^^^
4   PA1  PB12 PB13
    ^^^  ^^^^ ^^^^
5   PA10 PB1  PB0
    ^^^^ ^^^  ^^^

PA1: SD (4)    +++++
PA4: WS (1,3)  +++++
PA5: CK (1)    +++++
PA7: SD (1)     ------
PA10: SD (5)   +++++
PA15: WS (1,3)  ------
PB0: CK (5)     ++++++
PB1: WS (5)     +++++
PB3: CK (1,3)   ------
pb5: SD (1,3) - N/A
PB8: SD (5)     +++++
PB9: WS (2)     +++++
PB10: CK (2)    +++++
PB12: WS (2,4)  +++++
PB13: CK (2,4)  +++++
```

Microphones 1 and 2 are the left and right channels of I2S4, microphones 3
and 4 are the left and right channels of I2S5 (L/R select pin of each
microphone).

## Repository

- `source/` - target independent library units: packet format
  (`Mic_Array.Packets`), IPv4 address parsing
- `firmware/` - firmware crate for EMW3165 (`mic_array_emw3165`)
- `receiver/` - host program that receives the stream and writes a WAV file
  (`mic_array_receiver`)
- `testsuite/` - separate Alire crate for tests of the library
- `AGENTS.md` - repository-specific instructions for coding agents

## Firmware

Both I2S buses are masters, clocked by the same PLLI2S, so they run at the
same rate. DMA fills a circular buffer of each bus; each half of it (64
frames, 4 ms) becomes a UDP packet. The buses are enabled back to back in a
protected procedure of the highest priority. The time between both enables
(measured by the DWT cycle counter) is reported in each packet as
`Bus offset`.

Flash the BCM43362 firmware and NVRAM at `0x0804_0000` as described in the
[sdpcm](https://github.com/reznikmm/sdpcm) README (EMW3165 example). Then
build with WiFi credentials and the UDP destination:

```sh
export WIFI_SSID=... WIFI_PASSWORD=...
export MIC_ARRAY_HOST=192.168.1.10 MIC_ARRAY_PORT=5000
alr -C firmware build -- -s
```

The firmware prints progress and statistics (packets, lost packets, dropped
packets, capture restarts) to USART2 (PA2/PA3, 115200).

## Receiver

`mic_array_receiver` listens on a UDP port and writes a 4-channel 24-bit WAV
file (channel N is microphone N) at the sample rate of the first packet:

```sh
alr -C receiver build
receiver/bin/mic_array_receiver 5000 record.wav
```

Press Ctrl-C to stop: the receiver then writes the actual lengths to the WAV
header. If it is killed otherwise, the lengths stay 0xFFFF_FFFF, which most
tools read as "until the end of file". Lost packets (up to 1 s in a row) are
replaced with silence, late and duplicate packets are dropped. Capture
restarts, lost packets and changes of the bus offset are reported to stderr.

## Packet format

A packet is 784 bytes: a 16-byte header and 64 frames of 4 samples. All
numbers are little-endian.

| Offset | Size | Field |
| ------ | ---- | ----- |
| 0 | 1 | Format version, 1 |
| 1 | 1 | Flags: bit 0 - capture restarted, bit 1 - buses out of sync |
| 2 | 1 | Microphone count, 4 |
| 3 | 1 | Bytes per sample, 3 |
| 4 | 4 | Sequence number, unsigned |
| 8 | 4 | Actual sample rate in Hz, unsigned |
| 12 | 4 | Bus offset: start of I2S5 minus start of I2S4, ns, signed |
| 16 | 768 | 64 frames × 4 microphones × 24-bit signed samples |

Each packet carries the next 64 frames, so a gap in sequence numbers means
lost audio. After a capture restart (bit 0) the frames are not continuous
with the previous packet and the bus offset may change.

## Requirements

- [Alire](https://alire.ada.dev/)
- GNAT toolchain compatible with Ada 2022 (native for tests, `gnat_arm_elf`
  for the firmware)

## Build And Test

From repository root:

```sh
alr build
alr test
```

## Maintainer

[Max Reznik](https://github.com/reznikmm)

## License

Licensed under Apache-2.0 WITH LLVM-exception. See `LICENSES/` and `REUSE.toml`.

