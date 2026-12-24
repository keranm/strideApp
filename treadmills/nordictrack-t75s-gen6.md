# NordicTrack T 7.5 S (Gen 6)

## The machine

| | |
|---|---|
| Model | NordicTrack T 7.5 S (part number unknown) |
| Type | treadmill |
| Generation | 6, inferred from the USB id and protocol (not read from Equipment info) |
| Embedded type | unknown |
| System version | `MKA2_20230329` |
| Android | 9 |
| iFit / GlassOS version | iFit standalone 2.6.88, ERU 2.2.20 |
| Board firmware | unknown |
| Speed range | 1.5 to 19.0 km/h |
| Incline range | 0 to 12 % |

## The board

`console/usbprobe` was not run. From Android and the STRIDE log: USB
`0x213C`/`0x0002`, product string `ICON Generic HID`, FitPro 1, answers on
device `0x04`. Console model `MalataMediatekArgon2`.

## How far you got

- [ ] Factory reset (not recorded)
- [ ] Privileged mode (not recorded)
- [ ] iFit Admin disabled (iFit packages are disabled; Admin not recorded)
- [x] ADB: classic port 5555
- [ ] `unchain.sh` (not recorded)
- [ ] usbprobe
- [x] STRIDE connects and shows live values
- [x] Incline moves
- [x] Belt starts, changes speed, stops
- [ ] Safety key seen
- [ ] Powers on into STRIDE (set as home; not confirmed after a power cycle)
- [x] Walked on it

## Quirks

- The idle lockout is cleared before the belt starts.
- On stop, the board refuses Idle from Pause, so STRIDE goes via Results.
- The console STOP key pauses the board directly and STRIDE follows.
- The board reports the fan state.
- On v0.9.6 it sometimes would not start until a reboot. Cause not found.

## Tested by

akaroth, 24/12/2026, STRIDE v0.9.6 and v0.9.7.
