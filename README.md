# คู่มือใช้งานสคริปต์สำรองข้อมูล SD Card / USB Drive (`backup_sd_card.ps1`)

สคริปต์นี้ใช้สำหรับ **อ่านและบันทึกไฟล์ภาพดิบ (Raw Image `.img`)** ของ SD Card หรือ USB Drive ทั้งใบแบบอ่านอย่างเดียว (ปลอดภัย ไม่เขียนทับการ์ด) โดยจะบันทึกไฟล์ `.img` และ `backup_progress.txt` ไว้ใน **โฟลเดอร์เดียวกันกับที่วางสคริปต์นี้ (`$PSScriptRoot`)** โดยอัตโนมัติ

---

## 1. ไฟล์ในโฟลเดอร์นี้
- `backup_sd_card.ps1` — สคริปต์ PowerShell สำหรับ Backup การ์ด (ปรับให้ใช้โฟลเดอร์ปัจจุบันอัตโนมัติ)
- `README.md` — คู่มือการใช้งานฉบับนี้
- `sd_backup.img` (หรือ `rpi5_sd_backup.img`) — ไฟล์สำรองทั้งการ์ด
- `backup_progress.txt` — ไฟล์บันทึกความคืบหน้าล่าสุดระหว่างรัน

---

## 2. วิธีเปิด PowerShell แบบ Administrator (จำเป็น)
การอ่านข้อมูลระดับ Physical Drive (`\\.\PHYSICALDRIVE`) ต้องใช้สิทธิ์ Administrator:

1. กดปุ่ม **Windows** แล้วพิมพ์ `powershell`
2. คลิกที่ **Run as administrator** (ฝั่งขวา) -> กด **Yes**
3. เช็กที่แถบด้านบนของหน้าต่างว่ามีคำว่า **`Administrator:`** นำหน้า

> **ข้อควรระวัง (QuickEdit Mode):**
> ระหว่างที่สคริปต์กำลังวิ่ง **ห้ามคลิกเมาส์เข้าไปในพื้นที่ดำของหน้าต่าง PowerShell** เพราะ Windows จะเข้าโหมดเลือกข้อความแล้วหยุดสคริปต์ชั่วคราว ถ้าเผลอคลิกไปแล้ว ให้กดปุ่ม **`Esc`** หรือ **`Enter`** เพื่อปลดล็อก (อย่ากด `Ctrl+C` เพราะจะเป็นการยกเลิกสคริปต์)

---

## 3. วิธีรันใช้งาน

### แบบพื้นฐาน (แนะนำ: ย้ายเข้าไปในโฟลเดอร์ที่เก็บสคริปต์แล้วรัน)
```powershell
cd D:\RPi5_Backup
powershell -ExecutionPolicy Bypass -File .\backup_sd_card.ps1
```
- สคริปต์จะค้นหา USB Drive / SD Card อัตโนมัติ
- บันทึกไฟล์ลงโฟลเดอร์ปัจจุบันชื่อ `sd_backup.img` (เช็กพื้นที่ว่างก่อนเริ่มให้ด้วย)
- แสดงความคืบหน้าทุกๆ 16 MB และถ้าเจอจุดเสีย (Bad Sector) จะอ่านข้ามให้ทีละ Sector (512 bytes) ไม่หลุดกลางคัน

---

## 4. พารามิเตอร์เพิ่มเติม (ปรับแต่งตอนรันได้)

| พารามิเตอร์ | ค่าเริ่มต้น | ความหมาย |
| :--- | :--- | :--- |
| `-FileName` | `sd_backup.img` | เปลี่ยนชื่อไฟล์ `.img` ปลายทาง |
| `-OutputDir` | โฟลเดอร์ของสคริปต์ (`$PSScriptRoot`) | เปลี่ยนโฟลเดอร์ปลายทางที่ต้องการเซฟ |
| `-DiskNumber` | `-1` (หาอัตโนมัติ) | ระบุเลข Disk เองกรณีเสียบ USB ไว้หลายตัวพร้อมกัน |
| `-StartMB` | `0` | เริ่มอ่านต่อจากตำแหน่งที่กำหนด (หน่วย MB) สำหรับทำต่อ/ข้ามจุดเสีย |
| `-ReportEveryMB` | `16` | ความถี่ในการพิมพ์รายงานความคืบหน้า (หน่วย MB) |

### ตัวอย่างการปรับใช้ในสถานการณ์ต่างๆ

1. **ตั้งชื่อไฟล์เอง (เช่น แยกตามวันที่ หรือรุ่นบอร์ด):**
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\backup_sd_card.ps1 -FileName "rpi5_2026-12-01.img"
   ```

2. **กรณีเสียบ USB หลายตัวพร้อมกัน แล้วสคริปต์ถามให้เลือกเลข Disk:**
   ดูเลข `Number` ที่แสดงบนจอ (หรือเช็กด้วย `Get-Disk`) แล้วระบุ `-DiskNumber` เช่น Disk 2:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\backup_sd_card.ps1 -DiskNumber 2
   ```

3. **กรณีการ์ดค้างกลางทาง แล้วต้องการทำต่อ / กระโดดข้ามจุดที่ค้าง:**
   สมมติค้างอยู่ที่ `1024 MB` ให้สั่งเริ่มต่อที่ `1028 MB` (ข้ามไป 4 MB) บนไฟล์เดิม:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\backup_sd_card.ps1 -FileName "sd_backup.img" -StartMB 1028
   ```

4. **เช็กความคืบหน้าจากหน้าต่าง PowerShell อื่น (กรณีอยากแอบดูไฟล์ Log):**
   ```powershell
   Get-Content D:\RPi5_Backup\backup_progress.txt
   ```

---

## 5. เคล็ดลับการปรับโค้ดเบื้องต้น (ถ้าอยากแก้ไขเอง)
เปิดไฟล์ `backup_sd_card.ps1` ด้วย Notepad / VS Code แล้วแก้ส่วนบนสุด (`param(...)`) ได้เลย:
- อยากเปลี่ยนชื่อไฟล์เริ่มต้นถาวร -> แก้บรรทัด `[string]$FileName = 'sd_backup.img'`
- อยากให้เซฟลงโฟลเดอร์ที่เรากำลัง `cd` อยู่แทนโฟลเดอร์ของตัวสคริปต์ -> เปลี่ยน `$PSScriptRoot` เป็น `(Get-Location).Path`
- อยากให้รายงานถี่ขึ้นหรือห่างขึ้น -> แก้ `[int]$ReportEveryMB = 16`

---

## 6. การนำไฟล์ `.img` ไปใช้งานต่อ
- **ดึงข้อมูลจากพาร์ติชัน Linux (`ext4`) ผ่าน WSL2 (Ubuntu):** ใช้คำสั่งใน Ubuntu เพื่อ mount พาร์ติชันใน `.img` แบบอ่านอย่างเดียว (`mount -o loop,ro,offset=...`) และก๊อปไฟล์ออกมา
- **เขียนลง SD Card ใบใหม่:** สามารถนำไฟล์ `.img` ไป Flash ลง SD Card ใบใหม่ด้วย **Raspberry Pi Imager** (เลือก OS -> Use custom) หรือ **balenaEtcher** ได้ทันที
