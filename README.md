# GARUDA STRIKE: Battle for Sentosa Valley

Action RPG perang third-person 3D untuk **Godot 4**. Bisa dimainkan di **PC** (keyboard & mouse) dan di **HP Android** (kontrol layar sentuh lengkap).

Kamu prajurit Pasukan Garuda yang dikirim ke **Lembah Sentosa**, lembah seluas 400 × 400 meter yang diduduki **Legiun Besi**. Rebut kembali desa, pos, bukit radio, depot amunisi dan benteng musuh, naikkan level, beli senjata baru, lalu kalahkan Kolonel Draven dan tank beratnya.

Semua aset dibuat sendiri secara prosedural, tanpa satu pun file dari luar:
- **Model 3D** (prajurit, senjata, tank, rumah, tenda, pepohonan, jembatan) dibangun lewat kode.
- **Tekstur PBR** (albedo + normal map) dibuat dengan skrip Python.
- **Efek suara, ambience dan musik** juga disintesis dengan Python.
- **Ikon aplikasi dan lambang elang** digambar lewat kode (SVG).

![Menuju Desa Karang bersama regu](docs/screenshots/02_regu_menuju_desa.jpg)

| | |
|---|---|
| ![Menu utama](docs/screenshots/01_menu_utama.jpg) | ![Pertempuran di Desa Karang](docs/screenshots/03_pertempuran_desa.jpg) |
| ![Gerbang Benteng Besi dan tank Raksasa](docs/screenshots/04_benteng_besi.jpg) | ![Depot Timur](docs/screenshots/05_depot_timur.jpg) |
| ![Dialog dengan Mayor Hendra](docs/screenshots/07_dialog.jpg) | ![Toko Kopral Dewi](docs/screenshots/08_toko.jpg) |
| ![Layar karakter dan keahlian](docs/screenshots/09_karakter.jpg) | ![Peta taktis Lembah Sentosa](docs/screenshots/10_peta.jpg) |

**Tampilan di HP** (layar 20:9, kontrol sentuh, renderer Mobile):

![Kontrol layar sentuh di HP](docs/screenshots/11_hp_kontrol_sentuh.jpg)

*(Screenshot diambil dengan software renderer tanpa GPU, jadi pencahayaannya sedikit lebih kasar daripada di perangkat sungguhan.)*

---

## Main di HP Android

Butuh HP **Android 7.0 ke atas, 64-bit (ARM64)**. HP kelas menengah ke atas disarankan.

### Cara 1: pasang APK

1. Salin `GarudaStrike.apk` ke HP, lalu buka filenya.
2. Kalau Android menolak, izinkan **Instal aplikasi tidak dikenal** untuk aplikasi yang membuka file itu (file manager atau browser).
3. Buka **Garuda Strike** dari layar utama.

### Cara 2: export sendiri dari Godot di HP

Godot versi Android tidak butuh Android SDK maupun JDK untuk export.

1. Buka proyek ini di Godot (Android).
2. Pasang template export: **Editor → Manage Export Templates → Download and Install**. Versinya harus sama dengan versi Godot-nya.
3. Buka **Project → Export…**. Preset **Android** sudah ada di proyek ini (nama paket `com.garudastrike.game`, ikon, layar landscape, layar penuh).
4. Klik **Export Project…**, biarkan **Export With Debug** tercentang, lalu simpan sebagai `GarudaStrike.apk`.
5. Buka file APK itu untuk memasangnya.

### Cara 3: export dari PC

Godot di PC butuh Android SDK (platform-tools dan build-tools) serta JDK 17, yang diatur di **Editor Settings → Export → Android**. Setelah itu langkahnya sama: **Project → Export… → Android → Export Project**. Panduan lengkapnya ada di [dokumentasi Godot: Exporting for Android](https://docs.godotengine.org/en/4.8/tutorials/export/exporting_for_android.html).

> **Catatan pemasangan:** APK yang ditandatangani dengan kunci berbeda tidak bisa dipasang menimpa versi lama. Kalau muncul "Aplikasi tidak terpasang", hapus dulu versi lamanya. Simpanan permainan ikut terhapus.

### Kontrol layar sentuh

| Kontrol | Fungsi |
|---|---|
| Geser di **separuh kiri** layar | Stik analog: bergerak. Dorong sampai tepi atas (garis emas, **LARI**) untuk berlari |
| Geser di **separuh kanan** layar | Melihat / membidik. Bisa sambil berlari dengan jari kedua |
| Tombol **peluru** besar (kanan bawah) | Menembak. Tahan untuk tembakan beruntun; geser jarinya untuk membidik sambil menembak |
| Tombol **bidik** (lingkaran silang) | ADS / teropong. Ketuk sekali untuk menyalakan, ketuk lagi untuk mematikan |
| Tombol **panah melingkar** | Isi ulang |
| Tombol **panah ke atas** | Melompat |
| Tombol **panah ke bawah** | Jongkok / berdiri |
| Tombol **granat** | Lempar granat (angka = sisa granat) |
| Tombol **hati merah** (kiri panel senjata) | Pakai kotak P3K (angka = sisa P3K) |
| Ketuk **panel senjata** (bawah tengah) | Ganti senjata |
| Tombol **panah bolak-balik** (bawah peta mini) | Pindah bahu kamera |
| Ketuk **peta mini** | Peta taktis |
| Tombol **emas** yang muncul di dekat orang atau benda | Bicara / pakai / ambil. Kalau tertulis **TAHAN**, tahan sampai penuh |
| Tombol **orang** (kiri atas) | Layar karakter: statistik, keahlian, perlengkapan, misi |
| Tombol **jeda** (kiri atas) atau tombol **Kembali** HP | Jeda / tutup menu |

Di HP, **bantuan bidik** menarik bidikan sedikit ke arah musuh saat kamu membidik atau menembak. Bisa dimatikan di Pengaturan.

**Pengaturan khusus HP** (menu Pengaturan): sensitivitas geser kamera, ukuran tombol, bantuan bidik, skala antarmuka dan **Batas FPS**. Di HP permainan mulai dengan kualitas **Rendah** dan batas **30 FPS**. Kalau HP-mu kuat, naikkan kualitasnya atau pilih batas 60 FPS.

### Performa di HP (versi 1.2)

Versi 1.2 dibuat jauh lebih ringan untuk HP:

- **Batas 30 FPS** jadi bawaan di HP. Gerakan lebih stabil dan HP tidak cepat panas. Fisika permainan ikut berjalan 30 kali per detik.
- **Model jauh lebih sederhana (LOD).** Terrain, pohon, batu, prajurit dan senjata otomatis memakai model ringan saat jauh dari kamera. Segitiga yang digambar per frame turun dari sekitar 0,7–1,5 juta menjadi 0,2–0,5 juta, dan di peta bayangan dari sekitar 1 juta menjadi 80–180 ribu.
- **Shader versi HP.** Terrain tanpa normal map, air tanpa pantulan layar, langit yang tidak dihitung ulang tiap frame, efek layar tanpa salinan layar, dan daun tanpa kilap.
- **AI dan animasi hemat.** Prajurit yang jauh berpikir dan dianimasikan lebih jarang, dan prajurit yang jauh dari pertempuran diam sampai kamu mendekat. Di area ramai, waktu CPU untuk logika permainan turun sampai sekitar 40%.
- **Efek hemat.** Lampu kilatan tembakan, bekas peluru dan percikan dibatasi, dan efek yang jauh dari kamera dilewati.

Kalau masih patah-patah:

1. Pakai kualitas **Rendah** dan batas **30 FPS**.
2. Tutup aplikasi lain dan matikan mode hemat daya, karena mode itu menurunkan kecepatan CPU dan GPU.
3. Kalau HP mulai panas, istirahat sebentar atau jangan main sambil mengecas. HP yang panas otomatis memperlambat dirinya sendiri.

Permainan tersimpan otomatis saat kamu pindah ke aplikasi lain.

---

## Main di PC

1. Pasang **Godot 4** (diuji dengan **4.8**; versi 4.3 ke atas seharusnya bisa, tapi belum dites).
2. Buka Godot, klik **Import**, lalu pilih file `project.godot` di folder ini.
3. Saat pertama dibuka, Godot mengimpor semua tekstur dan suara. Ini butuh sekitar setengah menit.
4. Tekan **F5** (Run Project).

Saat dijalankan, lembah dibangun dulu di balik layar loading (beberapa detik), lalu muncul menu utama.

> Grafis: pilih kualitas di **Pengaturan** (Rendah, Sedang, Tinggi, Ultra). Ultra menyalakan pencahayaan global SDFGI dan butuh GPU yang kuat. Kalau FPS rendah, turunkan ke Sedang atau Rendah.

### Kontrol keyboard & mouse

| Tombol | Fungsi |
|---|---|
| W A S D | Bergerak |
| Mouse | Melihat / membidik |
| Klik kiri | Menembak |
| Klik kanan | Membidik (ADS), atau teropong untuk senapan runduk |
| Shift | Berlari (pakai stamina) |
| Spasi | Melompat |
| C / Ctrl | Jongkok (lebih akurat, lebih sulit terlihat) |
| R | Isi ulang |
| 1 – 5 / roda mouse | Ganti senjata |
| G | Lempar granat |
| Q / H | Pakai kotak P3K |
| E | Bicara, pakai, ambil (beberapa aksi harus ditahan) |
| V | Pindah bahu kamera |
| Tab / I | Layar karakter: statistik, keahlian, perlengkapan, misi |
| M | Peta taktis |
| Esc | Jeda / kembali |

---

## Cara bermain

Kamu mulai di **Posko Garuda** (barat daya lembah). Bicara dengan perwira bertanda **!** untuk menerima misi. Tanda **?** berarti misi siap dilaporkan.

**Misi utama** (dari Mayor Hendra):
1. **Operasi Fajar**: rebut Desa Karang.
2. **Mata dan Telinga**: hancurkan menara radio di Bukit Elang. Selama menara berdiri, musuh bisa memanggil bala bantuan.
3. **Api di Gudang**: hancurkan tiga tumpukan amunisi di Depot Timur.
4. **Kepala Ular**: serbu Benteng Besi, hancurkan tank *Raksasa* dan lumpuhkan Kolonel Draven.

**Misi sampingan**:
- **Dokumen Rahasia** (Letnan Sari): kumpulkan 5 dokumen intel, satu di tiap pos musuh.
- **Pemburu** (Sersan Bayu): lumpuhkan 30 tentara Legiun.

**NPC lain di posko:**
- **Kopral Dewi** menjual senjata, peningkatan, amunisi dan perlengkapan.
- **Dokter Rahmat** merawat luka sampai penuh.

Setiap wilayah yang dibersihkan dari musuh **direbut**: bendera berganti menjadi Garuda, kamu dapat XP dan kredit, dan pasukan kawan ikut menjaga wilayah itu.

Dua prajurit regu (**Pratu Joko** dan **Prada Wayan**) ikut bertempur bersamamu. Kalau gugur, mereka diganti dari posko setelah satu menit.

Kalau kamu gugur, tekan **Spasi** (di HP: **ketuk layar**) untuk dievakuasi ke posko. Biayanya 10% kredit.

---

## Sistem RPG

- **Level & XP**: dari melumpuhkan musuh (+bonus tembakan kepala), menemukan dokumen intel, merebut wilayah dan menyelesaikan misi. Level maksimum 20.
- **Keahlian**: setiap naik level dapat 1 poin. Ada 5 keahlian, masing-masing sampai tingkat 5:

  | Keahlian | Efek |
  |---|---|
  | Vitalitas | +HP maksimum |
  | Penembak Jitu | +damage, peluru lebih presisi |
  | Ketahanan | +stamina, lari lebih cepat |
  | Logistik | Isi ulang lebih cepat, +kapasitas amunisi |
  | Baja | Damage diterima berkurang, +kapasitas granat |

- **Senjata**: P-9 Pistol, AR-7 Senapan Serbu, SG-12 Shotgun, DMR-50 Runduk dan RL-4 Peluncur Roket. Tiap senjata bisa ditingkatkan sampai 3 kali (per tingkat: damage +12%, magasin +20%, isi ulang 8% lebih cepat).
- **Perlengkapan**: kotak P3K, granat dan pelat rompi (armor).
- **Rampasan**: musuh menjatuhkan amunisi, kredit, kadang P3K dan granat.
- **Simpan / Muat**: lewat menu jeda (Esc, atau tombol jeda di HP). "Lanjutkan" di menu utama memuat simpanan terakhir. Permainan juga tersimpan otomatis saat melapor misi, dan di HP saat aplikasi ditinggal. Wilayah yang direbut, bangunan yang hancur dan dokumen yang diambil ikut tersimpan.
- **Tingkat kesulitan**: Mudah, Normal, Sulit. Memengaruhi akurasi musuh dan damage yang kamu terima.

---

## Musuh

| Musuh | Ciri |
|---|---|
| Prajurit Legiun | Senapan serbu, paling banyak |
| Penembak Berat | Senapan mesin, HP besar |
| Penembak Runduk | Jarak jauh. Lensa teropongnya berkilau, jadi itu tanda bahaya |
| Perwira Legiun | SMG, cepat dan agresif |
| Kolonel Draven | Bos di Benteng Besi |
| Tank *Raksasa* | Hanya bisa dirusak ledakan (roket/granat). Meriamnya mematikan |

Perilaku AI:
- **Melihat dan mendengar**: punya sudut pandang, mengecek garis pandang, dan mendengar tembakan serta ledakan. Kewaspadaannya naik bertahap, tidak langsung tahu posisimu.
- **Bertempur**: bergerak menyamping, jongkok, menjaga jarak, melempar granat, dan mencarimu di posisi terakhir kamu terlihat.
- **Akurasi**: tembakan mereka makin tepat seiring waktu, dan perlindungan benar-benar menahan peluru.
- **Bala bantuan**: datang lewat radio selama menara di Bukit Elang masih berdiri.

---

## Isi proyek

```
project.godot               pengaturan proyek (PC + Android)
export_presets.cfg          preset export Android (siap pakai)
icon.svg                    ikon proyek
scenes/main.tscn            scene utama (semuanya dibangun lewat kode)
scripts/
  main.gd                   alur: loading → menu utama → permainan
  autoload/                 GS (status RPG, simpan/muat, pengaturan, mode sentuh), Audio, FX
  world/                    terrain, vegetasi, bangunan, jalan, sungai, langit, navmesh
  gen/                      pembuat model: prajurit, senjata, kendaraan, material
  actors/                   pemain, AI prajurit, NPC, tank, animasi prosedural
  combat/                   balistik, granat, roket, objek yang bisa dihancurkan
  game/                     data (senjata, misi, dialog), director, pickup, interaksi
  ui/                       HUD, kontrol sentuh, minimap & peta, dialog, toko, layar karakter, menu
  debug/                    alat uji otomatis dan pembuat ikon (tidak dipakai saat bermain)
shaders/                    terrain, air, rumput, dedaunan, langit, bendera, efek layar
assets/textures, assets/audio   hasil generator Python
assets/icons/               ikon aplikasi Android, layar pembuka dan lambang elang
tools/                      generator aset (Python)
docs/screenshots/           screenshot untuk README (diabaikan Godot lewat .gdignore)
```

### Membuat ulang aset

Butuh Python 3 dengan `numpy`, `scipy`, `Pillow` dan `soundfile`:

```
python3 tools/gen_textures.py
python3 tools/gen_audio.py
python3 tools/fix_imports.py   # setelah Godot membuat file .import
```

Ikon, layar pembuka dan lambang dibuat ulang dengan Godot sendiri:

```
godot --headless --path . -s res://scripts/debug/make_icons.gd
```

### Mode uji (untuk pengembang)

Tambahkan argumen setelah `--` saat menjalankan Godot dari terminal:

| Argumen | Fungsi |
|---|---|
| `--test` | Bangun dunia, cetak statistik node & jalur navigasi, lalu keluar |
| `--playtest` | Simulasi pertempuran otomatis, cetak perilaku AI (bisa `--headless`) |
| `--gameshots` | Ambil screenshot gameplay ke `../shots/` |
| `--uishots` | Telusuri semua menu & layar UI dan ambil screenshot |
| `--savetest` | Uji simpan → muat lewat reload scene sungguhan (bisa `--headless`) |
| `--rigtest` | Jejeran model prajurit dalam berbagai pose |
| `--touch` | Paksa mode layar sentuh di PC (kontrol sentuh, tanpa mouse) |
| `--phone` | Anggap layarnya seukuran HP (dipakai bersama `--touch`) |
| `--touchtest` | Uji semua kontrol sentuh dengan sentuhan tiruan, beberapa jari sekaligus (bisa `--headless`) |
| `--lite` | Paksa jalur grafis versi HP di PC |
| `--perftest` | Ukur performa di beberapa titik: waktu CPU, waktu frame, draw call dan segitiga (layar dan bayangan). Tambah `--quick` untuk versi singkat, `--top` untuk daftar mesh terberat. Jalankan di jendela (bukan `--headless`) supaya hitungan segitiganya benar |
| `--shots` | Ambil screenshot dari sudut kamera tetap ke `../shots/`, misalnya `--view=overview,village` |

Contoh:

```
godot --path . -- --playtest
godot --headless --fixed-fps 60 --path . -- --touch --phone --touchtest
godot --path . -- --touch --phone      # coba tampilan HP di PC (mouse meniru satu jari)
godot --rendering-method mobile --path . -- --touch --phone --perftest --quick   # ukur performa dengan setelan HP
```

Cek kompilasi semua skrip sekaligus: `godot --headless --path . -s res://scripts/debug/check_all.gd`

---

## Catatan jujur / keterbatasan

- **Bukan grafis AAA.** Semua model dibuat dari kode, bukan dipahat seniman. Pencahayaan, material PBR, kabut, bayangan dan efeknya digarap supaya terlihat serealistis mungkin, tapi tetap terlihat seperti game indie bergaya *low-poly realistis*.
- **Animasi prosedural.** Gerakan prajurit (jalan, lari, membidik, jongkok, terkena tembakan, jatuh) dihitung lewat kode, bukan motion capture. Hasilnya cukup hidup, tapi tidak semulus game besar.
- **Belum dimainkan manusia di perangkat sungguhan.** Lingkungan pembuatannya tanpa kartu grafis, tanpa mouse/keyboard dan tanpa HP. Semua sistem sudah diuji otomatis: AI, pertempuran, perebutan wilayah, tank, bos, semua menu, simpan/muat, dan semua kontrol sentuh (dengan sentuhan tiruan). Tampilan HP dicek di layar 20:9. Yang belum teruji: performa di PC dan HP sungguhan, serta rasa kontrol dan keseimbangan tingkat kesulitan. Kalau terasa terlalu susah atau gampang, angka-angkanya ada di `scripts/game/data.gd`.
- **HP:** grafis versi HP lebih sederhana (tanpa SSAO, SSR dan SDFGI; bayangan, rumput dan detail di kejauhan dikurangi). Optimasi versi 1.2 diukur dengan renderer Mobile di PC tanpa GPU, belum di HP sungguhan, jadi angka FPS di HP-mu bisa berbeda. Kalau masih patah-patah, ikuti tips di bagian **Performa di HP**.
- **Satu peta**, tanpa dukungan gamepad, dan dialog berupa teks (tanpa suara).
- Dunia dibangun ulang tiap kali permainan dimuat. Ini cepat (beberapa detik di PC) karena semuanya prosedural.
- Simpanan dari versi lama (*Garis Depan*) tidak terbaca lagi karena nama game dan file simpanannya berubah.

Selamat bertugas, prajurit. 🦅
