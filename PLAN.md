# PLAN: RPi5 kernel debug — черен екран fix

## Context

Компилираното ядро 6.19.10 за RPi5 boot-ва (не е stock 6.12.75), но дава черен екран.
Сравнение stock vs наш config показа ключова разлика: **`CONFIG_FB_SIMPLE=y`** липсва в нашия build.

Stock RPi OS ядрото ползва `FB_SIMPLE` (simplefb) за early framebuffer — firmware-ът
инициализира HDMI и създава simple-framebuffer DT node, а `FB_SIMPLE` го поема.
Без него = черен екран след boot.

## Стъпки

### 1. Провери нашия kernel config (READ-ONLY) ✅ DONE
- Stock: `FB_SIMPLE=y`, `DRM_VC4=m`, `DRM_SIMPLEDRM=not set`
- Наш: `FB_SIMPLE=not set`, `DRM_VC4=y`, `DRM_SIMPLEDRM=not set`
- **Липсва: `FB_SIMPLE=y`** — root cause на черния екран

### 2. Провери stock config опции ✅ DONE  
- Извлечен от `tools/flash_orig/p2/config-6.12.75+rpt-rpi-v8`
- Запазен като `configs/stock-rpi5.config`

### 3. Махни initramfs временно от ядрото
- В `build-rpi5-on-shp.sh`: коментирай `INITRAMFS_SOURCE` реда
- По-малко ядро, по-бърз build, изолиране на проблема

### 4. Добави липсващите опции в build скрипта
Файл: `build-rpi5-on-shp.sh` — добави след GPU секцията:
```bash
# Early framebuffer — FB_SIMPLE (firmware-provided simplefb)
$SCFG --enable FB
$SCFG --enable FB_SIMPLE
$SCFG --disable DRM_SIMPLEDRM  # conflicts with FB_SIMPLE
```

Също провери дали `FB=y` е в config-а (FB_SIMPLE depends on FB).

### 5. Тест по TFTP boot
- Rebuild на shp с новия config
- Копирай Image-rpi5 в tftpboot/ (bind-mounted на /tftpboot)
- Копирай на SD boot partition: `cp /tftpboot/kernel_2712.img /mnt/sd-boot/`
- Boot RPi5

### 6. EEPROM BOOT_ORDER (нисък приоритет)
- `rpi-eeprom-config` е наличен на st
- `prepare-pxe-sd.sh` готов — флашва BOOT_ORDER=0xf21
- Ще позволи TFTP boot без ровене в SD
- НЕ е блокер — може да се направи по-късно

### 7. Изводи и предположения
- Документирай в `docs/RPI5_BOOT.md`
- Запиши като PLAN.md в проекта

## Критични файлове
- `build-rpi5-on-shp.sh` — добави `FB_SIMPLE=y`
- `configs/rpi5.config` — source config (ще се обнови след build)
- `configs/stock-rpi5.config` — reference (stock RPi OS 6.12.75)
- `tftpboot/` — bind-mounted на `/tftpboot`
- `boot-files/config.txt` — boot конфигурация
- `docs/RPI5_BOOT.md` — документация

## Верификация
1. Build на shp: `bash build-rpi5-on-shp.sh`
2. Провери build output: `grep FB_SIMPLE build-rpi5/.config` → трябва `=y`
3. Копирай в tftpboot/, после на SD
4. Boot RPi5 → трябва да има конзолен изход на HDMI
