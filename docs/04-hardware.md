# Hardware

One meter node per home: a PZEM-004T V3 measures the mains, an ESP32 reads it and uploads, and a USB phone charger powers both. Nothing on the low-voltage board touches 220 V.

## 1. Parts

Prices were checked on 5 December 2026 on the stores' own sites. Check price and stock again on the day you buy.

| # | Part | Qty | Why | RAM-E (EGP) | Most Electronic (EGP) |
|---|---|---|---|---|---|
| 1 | PZEM-004T V3 **100 A** with split-core CT | 1 | The meter: voltage, current, power, power factor, energy over UART | Not sold | Not sold |
| 2 | ESP32 30-pin dev board, CP2102, micro-USB | 2 (1 spare) | Reads the PZEM, uploads over Wi-Fi | [280 each = 560](https://www.ram-e-shop.com/shop/kit-esp32-esp32s-30pin-esp-32s-30pin-development-board-wifi-bluetooth-with-new-cp2102-chip-7433) | [299 each = 598](https://mostelectronic.com/shop/arduino-development-boards/esp-32-development-board-wifi-bluetooth/) |
| 3 | Logic level converter 3.3/5 V, bi-directional | 1 | PZEM 5 V TX down to ESP32 3.3 V RX | [28.50](https://www.ram-e-shop.com/shop/kit-logic-level-bi-logic-level-converter-bi-directional-3-3v-5v-7086) | [44 (4-channel)](https://mostelectronic.com/shop/sensors/4-channel-logic-level-converter-bi-directional/) |
| 4 | Capacitor 1000 µF 16 V, plus one 100 nF ceramic | 1 + 1 | Keeps Wi-Fi bursts from pulling the 5 V line down | [1.75](https://www.ram-e-shop.com/shop/c-1000u16v-capacitor-1000uf-16v-6101) + about 1 | [2.25](https://mostelectronic.com/shop/components/capacitors/radial-electrolytic-capacitors/electrolytic-capacitor-1000uf-16v/) + about 1 |
| 5 | Dot board | 1 | Holds the ESP32 and the converter | [12 (9 x 7 cm)](https://www.ram-e-shop.com/shop/pcb6-holes-9-5x7-pcb-9x7-cm2-dots-holes-sku-pcb6-5869) | [24.09 (7 x 10 cm)](https://mostelectronic.com/shop/pcb/pcb-pcb/pcb-fr2-circuit-board-7-x10-cm-pointing/) |
| 6 | Female-female jumper wires, 20 cm | 1 set | UART and 5 V leads | [35 (set of 40)](https://www.ram-e-shop.com/shop/ph62-ff-20cm-ph62-20cm-female-to-female-40-jumper-wires-set-7189) | [0.86 each, 10 = 8.60](https://mostelectronic.com/shop/wires-crocodiles/female-to-female-jumper-wire-1-pin-20cm/) |
| 7 | 2-pin PCB screw terminal, 5 mm | 2 | Holds the 5 V and UART leads firmly | [3 each = 6](https://www.ram-e-shop.com/shop/r-3-roseta-2pin-2-pin-pcb-screw-terminal-block-pitch-5mm-r-3-5854) | [4.68 each = 9.36](https://mostelectronic.com/shop/connectors/terminal-blocks/2-pin-pcb-mount-screw-terminals-block-pitch-5mm-r-3/) |
| 8 | Plastic project box, 200 x 130 x 60 mm | 1 | Keeps the PZEM's mains side apart from the low-voltage side | [165 (XU-360)](https://www.ram-e-shop.com/shop/box-xu360-plastic-project-box-xu-360-size-200x130x60-mm-8982) | Not sold |
| 9 | Data USB cable and a 5 V 2 A charger | 1 | Power and flashing | Usually owned | |
| | **Total without the PZEM** | | | **about 809** | **about 687, box bought elsewhere** |
| | **Total with a PZEM at about 500** | | | **about 1,309** | |

**Where to buy.** Order everything from RAM-E in one go. It is cheaper or equal on every part except loose jumpers, and it is the only one of the two with a project box. Most Electronic is the backup if a RAM-E item runs out.

**Under 1,000 EGP.** Buy one ESP32 instead of two (minus 280) and the [XU-129 box, 120 x 75 x 30 mm](https://www.ram-e-shop.com/shop/box-xu129-plastic-project-box-xu-129-size-120x75x30-mm-8981) at 70 instead of the XU-360 (minus 95). That gives about 934 EGP with the PZEM. The smaller box is tight for the PZEM (74 x 31 mm) beside the ESP32, so measure before buying.

## 2. Finding the PZEM-004T

Buy the **100 A** version with the **current transformer (CT)**. The 10 A version has an internal shunt and passes the load current through the board.

Twelve Egyptian stores were checked on 5 December 2026:

| Store | What its site showed | Price (EGP) | Stock |
|---|---|---|---|
| [Electra Store](https://electra.store/products/pzem-004t-single-phase-smart-energy-meter-220v-100a) | PZEM-004T 100 A | 550 | Out of stock |
| [Free Electronics](https://free-electronic.com/?s=pzem&post_type=product) | "PZEM-061 100A", filed under panel meters, so probably the display meter without UART | 500 | Sold out |
| [desertcart Egypt](https://www.desertcart.com.eg/products/98827688-pzem-004-t-current-voltage-power-energy-multimeter-module-ac-80-260-v-100-a-with-current-transformer) | PZEM-004T 100 A with CT, shipped from the USA | Shown after sign-in | In stock, delivery 22-24 December |
| RAM-E, Most Electronic, Makers Electronics, Future Electronics, ElectroHub, Amazon.eg | No PZEM listed | | |
| UGE, Ekostra, Micro Ohm, Jumia, El Gammal, ElectroBom, InnoFab, Noon | Could not be read (bot checks or no usable search) | | Not verified |

**In-stock alternative: [JSY-MK-163 at Makers Electronics](https://makerselectronics.com/product/jsy-mk-163-single-phase-mutual-inductance-electric-energy-metering-module/), 850 EGP.** A single-phase energy module with TTL Modbus-RTU output, 1-300 V and up to 50 A. It fits the same design with three changes:

1. Firmware: read the JSY register map instead of using the PZEM library. Only the read function in the firmware changes; the averaging, buffer and upload stay the same.
2. Range: 50 A instead of 100 A. Enough for the bench board (16 A breaker) and most flats; check the home's main breaker before a home test.
3. CT type: ask the seller whether the CT is split-core or closed. A closed CT means the electrician routes the live wire through it.

**Plan.**
1. Ask Electra Store and Free Electronics when the PZEM-004T 100 A is back, and ask Free Electronics whether its PZEM-061 has a UART port.
2. If neither has a date before mid-December, buy the JSY-MK-163.
3. desertcart is the import fallback. Sign in to see the price first; imported listings often cost several times the local price.

## 3. Wiring (low-voltage side only)

| From | To |
|---|---|
| PZEM 5V | USB 5 V (ESP32 VIN) |
| PZEM GND | ESP32 GND |
| PZEM TX | Converter high side -> low side -> ESP32 GPIO16 (RX2) |
| PZEM RX | ESP32 GPIO17 (TX2). The PZEM's opto input accepts 3.3 V; confirm on the bench |
| Converter HV and LV | 5 V and 3.3 V from the ESP32 |
| 1000 µF and 100 nF | Across VIN and GND, close to the ESP32 |

Before closing the box, measure the voltage at ESP32 RX with a multimeter. It must not exceed 3.3 V. The older firmware comment mentions a 1k/2k resistor divider; the level converter replaces it.

## 4. Safety

- A qualified electrician wires the PZEM's 220 V terminals and places the CT, and signs off the installation. The team works only on the USB-powered side.
- The CT clamps **one** live wire. Around a two-core cable the two currents cancel and the reading is close to 0 A.
- The project box keeps the PZEM's mains terminals on one side and the ESP32 on the other. Nothing on the dot board connects to mains.
- The ESP32 and the PZEM's logic side run from a 5 V USB charger, so there is no mains power supply on the low-voltage board.
- No one opens the box while the mains side is live.

## 5. Bench board for tests and the demo

Built by the electrician from parts bought at an electrical shop:

| Part | Note |
|---|---|
| 16 A breaker | Protects the board |
| 2.5 mm² wire | Mains wiring |
| 2 or 3 switched sockets in one box | The test appliances plug in here |
| Short lead with the live wire separated | Passes through the CT, so the CT sees one wire |

The bench board is where the accuracy tests run: a kettle, a heater and a washing machine (or a fan as a small load) switched on and off while the ground-truth logger records each switch ([10-testing.md](10-testing.md)).

## 6. Known limits of the measurement

- Loads under about 20 W cannot be told apart with a 100 A CT. Phone chargers and LED lamps blend into the background.
- The PZEM reports at most about once a second, which is why the meter samples at 1 Hz.
- The 8-second average hides events shorter than a few seconds. A microwave's on/off cycling is smoothed; a kettle, a heater or a washing machine's heating phase is not.
- Accuracy target: within 3% of a reference plug-in power meter on a kettle and a heater. A cheap plug-in wattmeter is enough as the reference.

## 7. Not bought for the prototype

| Part | Why not |
|---|---|
| [HLK-3M05B 220 V to 5 V, 0.6 A](https://www.ram-e-shop.com/shop/ac-dc-hlk3m05b-hlk-3m05b-ac-dc-module-3w-220vac-to-5vdc-pm01-9573) (RAM-E, 120) | The USB charger is safer and has more current for Wi-Fi bursts |
| [SCT-013 100 A clamp](https://www.ram-e-shop.com/shop/kit-cs-ac-100a-ac-100a-current-sensor-module-sct013-100a-50ma-7275) (RAM-E, 350) | Backup only if no PZEM or JSY can be found. It also needs an ADC, a burden resistor and a voltage reference, and it gives no power factor |
| DS3231 real-time clock | NTP gives the time; the board drops rows recorded before the first sync |
| [AC panel meter](https://www.ram-e-shop.com/shop/panel-va-digital-ac-digital-panel-meter-lcd-a-v-w-power-energy-overload-alarm-7139) (RAM-E, 595, out of stock) | A cheap plug-in wattmeter does the same job as a reference |
