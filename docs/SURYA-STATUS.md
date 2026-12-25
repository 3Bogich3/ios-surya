# Surya: состояние сборки (2026-12-25)

Что реально лежит в форке и что уже собрано локально.

## Собрано локально

| Артефакт | Назначение |
| --- | --- |
| `out/surya-shim-diag.img` (749 568 байт) | Диагностический boot.img v2: shim + surya DTB + пустой ramdisk. Ядро не нужно. Запускается только в RAM: `fastboot boot out/surya-shim-diag.img`. |
| `shim/out/surya.adt` (10 088 байт) | ADT, сгенерированный `tools/mkadt.py --highmem` (без `/product`: нет `research/ipsw-x/d22ap.adt`). |
| `build-surya.sh` | `diag` — диагностический образ; `full` — payload (ядро + ADT + boot-args) + shim. |

DTB для surya взят из `backup/surya-recovery.img` (OrangeFox/recovery для surya,
`dtb/boot_unpacked/dtb`, 560 960 байт): в дереве есть `novatek,NVT-ts-spi`,
`novatek-mp-criteria-5936`, панели `nt36672c_huaxing/tianma`. `~/boot.img`
для этого не подошёл: там generic SDMMAGPIE DTB без surya-узлов.

Shim прошит в RAM через `fastboot boot`: в RAM-режиме ничего не пишется в
разделы; `test_ufs()` в shim выполняет только READ-команды.

Что должен показать экран при удачном запуске diag-образа:
`SHIM  sweet milestone 4: xnu loader` → `LOADER no initrd in /chosen` →
`UFS  milestone 5 probe (read-only)` и строки с регистрами/чтением GPT.
Через ~3 минуты shim перезагрузит телефон.

## Чего пока нет и почему

1. **Ядро XNU (`kernel.development.sweet`)**. Собирается только на macOS-раннерах
   GitHub Actions (`.github/workflows/xnu.yml`); на Linux не собирается.
   В форке `3Bogich3/ios-surya` нет ни одного запуска Actions, готового ядра
   в репозитории нет. Все патчи `xnu/patches/` — `sweet` (`MACHINE_CONFIG=SWEET`);
   отдельной `surya` конфигурации ядра нет. Для surya это допустимо на первом
   этапе (тот же SM7150, те же адреса GIC/UFS/framebuffer), но touch-драйвер
   sweet (Goodix) на surya работать не будет — обязателен `sweettouch=0`.
   Как получить ядро: включить Actions в форке, запустить workflow `xnu`,
   скачать артефакт `xnu-kernel`, положить `kernel.development.sweet` в
   `xnu/out/`, затем `./build-surya.sh full` → `out/surya-ios-boot.img`.
2. **Корневая ФС iOS (`ios16-root.simg`)**. Нужен IPSW iPhone X iOS 16.7.16
   (20H392), `apfs-fuse`, `hfsprogs`, `sudo` для `tools/mkiosroot.sh`
   (~16 ГБ образ, затем `fastboot flash userdata` — стирает данные Android).
   Также из IPSW нужен `d22ap.adt` (`tools/remotezip.py` + `ipsw`) для узла
   `/product` в ADT.
3. **Драйвер тачскрина surya** (Novatek NVT-ts-spi, QUP SE0 `0x88000`,
   GPIO reset 8 / irq 9) — не написан; в форке только документация и
   неинтегрированные исходники `sweetgl`/`sweetgpu-ca` из других проектов.
4. **`mkadt.py`** не имеет отдельного `--surya`; значения совпадают со sweet
   по адресам, кроме touch/панели, которые в ADT не входят.

## Что изменено в форке локально

- `shim/build.sh`: `strtonum` заменён на переносимую арифметику bash (mawk),
  вместо сломанного `/usr/bin/mkbootimg` (нет модуля `gki`) используется
  `tools/mkbootv2.py` из этого же форка.
- Добавлен `build-surya.sh`.

## Проверки

- `./build-surya.sh diag` — образ собран, sha256
  `ddf29eb5250a4950b38e60e59c5a398c993b660045d7d648fa983fc769ea0995`.
- `unpack_bootv2.py` подтвердил совпадение kernel/dtb после упаковки.
## Живой запуск и данные с экрана (2026-12-25, 15:57)

Телефон в fastboot (`dfdd3264`): `product: surya`, `variant: SM7 UFS`,
`unlocked: yes`, `battery-voltage: 3935`. `fastboot boot out/surya-shim-diag.img`
→ `Sending 'boot.img' (732 KB) OKAY`, `Booting OKAY`. Ничего не прошивалось.

Вывод shim на экране (с фото):

```
SHIM    sweet milestone 4: xnu loader
INITRD  lo=856FE000 hi=856FE062
LOADER  no SWEETXNU payload

UFS     milestone 5 probe (read-only)
UFS     ver=00000210 cap=1587031F
UFS     hce=00000001 hcs=0000010F
UFS     is=00000400 rsr=00000001
UFS     utrlba=999F1000 hi=00000000
UFS     dbr=00000000 nutrs=00000020
UFS     ours=80095000 rsr=00000001
UFS TUR rc=00000000 ocs/st=00000000
UFS CAP rc=00000000 ocs/st=00000000
UFS LUN0 lastlba=01CB97FF blk=00001000
UFS READ rc=00000000 ocs/st=00000000
UFS MBR sig=0000AA55 type=000000EE
UFS GPT EFI PART
UFS GPT entries=00000020 lba=00000002
minidump lba=00002208 MiB=00000080
cust    lba=0000A208 MiB=00000400
 fs     ext4
recovery lba=0004A208 MiB=00000080
cache   lba=00053218 MiB=00000180
 fs     ext4
exaid   lba=0006B218 MiB=00000180
super   lba=00084A18 MiB=00002000
userdata lba=00284A18 MiB=0001A34D
 fs     f2fs

UFS     probe done, reset in ~3 min
```

Что это подтверждает на surya:

- ABL отдал shim рабочий framebuffer (консоль читается), живой FDT и ramdisk
  (98-байтный пустой cpio по адресу `0x856FE000`); payload не найден — ожидаемо.
- UFSHCI 2.1 (`ver=0x210`), 32 слота UTRL (`nutrs=0x20`), блок 4096 байт,
  LUN0 = 0x01CB9800 блоков = 123 371 257 856 байт ≈ 114.90 GiB (128 GB флешка).
- GPT (32 записи с LBA 2): `minidump` 128 MiB, `cust` 1024 MiB (ext4),
  `recovery` 128 MiB, `cache` 384 MiB (ext4), `exaid` 384 MiB,
  `super` 8192 MiB, `userdata` 107 341 MiB ≈ 104.83 GiB (f2fs), LBA 0x284A18
  (смещение 0x284A18000 = 10.072 GiB). Свободного места под 16-ГиБ rootfs
  достаточно; `fastboot flash userdata` перезапишет именно её.
- UFS-драйвер shim только читает (TUR/CAP/READ10), записи нет.

Сборка ядра, QEMU-прогон ядра и установка rootfs не выполнялись.

## Артефакт из загрузок

`/home/bogich/Загрузки/ios-surya-main` — старый снапшот upstream `ios-sweet`
(22 окт 2026), к surya-порту отношения не имеет: только `shim/out/*.o` и
`Image`, ядра (`xnu/out`) и payload там нет.
