# Ketik 1.4

Aplikasi native macOS portable untuk mengetik teks ke aplikasi lain. Offline, tanpa dependensi pihak ketiga, akun, atau layanan jaringan. Teks dan hasil latihan hanya berada di memori selama aplikasi terbuka.

## Pakai aplikasi

1. Ekstrak ZIP dan simpan Ketik.app di lokasi tetap sebelum memberi izin.
2. Aktifkan Ketik di System Settings → Privacy & Security → Accessibility. Pada macOS 27.0–27.2, menunya bernama Device Control and Data Access. Setelah izin diberikan, pilih Cek izin. Jika entri sudah aktif tetapi app masih menolak, hapus entri lama, tambahkan kembali bundle baru, lalu buka ulang app.
3. Tempel teks, pilih Ketik ke aplikasi, dan atur tempo.
4. Mulai · 5 detik memberi waktu memilih input. Alternatif: fokuskan input tujuan dahulu, lalu tekan ⌘⌥Return; aplikasi tujuan disimpan saat shortcut ditekan dan proses dimulai setelah tiga detik.
5. ⌘⌥P untuk jeda/lanjut; ⌘⌥. untuk stop. Lanjut meneruskan posisi terakhir setelah countdown tiga detik. Setelah Stop, Mulai mengulang dari awal.

## Tempo dan metrik

Tempo adaptif aktif secara default: kisaran ±20% dari slider, dengan batas global 15–150 WPM. Angka 50 menghasilkan rentang target per frasa 40–60 WPM. Target bergeser perlahan setelah beberapa kata; teks tanpa spasi dibagi menjadi bagian terbatas. Setiap bagian menganggarkan waktu termasuk jeda otomatis. Matikan Tempo adaptif untuk mengalibrasi seluruh teks ke satu rata-rata WPM tetap.

WPM memakai konvensi lima karakter per kata. WPM terukur dihitung dari timestamp pengiriman/latihan dalam jendela maksimum sepuluh detik aktif. Ini mengukur pengiriman, bukan konfirmasi penerimaan. Jeda otomatis ikut menurunkan angka; countdown dan jeda manual dikecualikan. Angka mulai tersedia setelah satu detik dan dapat sesaat keluar dari rentang target per frasa.

Sisa waktu berdasarkan rencana ritme yang dibuat di latar belakang dan posisi terakhir, termasuk countdown saat aktif. Keterlambatan sistem atau aplikasi tujuan dapat membuat durasi aktual lebih panjang. Tidak ada upaya mengejar waktu dengan mengetik sekaligus setelah jeda.

## Typo dan koreksi

Pilih 0 (default), 1–2, 2–3, atau 3–4 typo per sesi. Jumlah diambil acak dari rentang pilihan dan dibatasi jumlah kata yang memenuhi syarat. Setiap kata dipilih secara acak tanpa pengulangan. Typo hanya pada kata Latin A–Z/a–z dengan minimal tiga huruf. Angka, simbol, baris baru dan karakter Unicode kompleks tidak dijadikan salah ketik.

Ada tiga variasi: huruf pertama tetangga, huruf terakhir tetangga, atau dua huruf terakhir tertukar. Huruf tetangga ditentukan dari posisi tombol fisik dan keluaran layout aktif. Huruf yang salah diketik, dilepas, dihapus lewat Backspace, lalu diketik ulang dengan benar sebelum melanjutkan. Backspace tidak melintasi awal kata atau menghapus teks yang ada sebelum sesi.

Jangan mengedit atau memindahkan kursor saat sesi berjalan. Jeda/lanjut mempertahankan posisi dalam urutan koreksi. Stop segera membatalkan langkah berikutnya dan melepas tombol; jika dihentikan saat typo belum dikoreksi, app memberi pesan untuk memeriksa ujung teks. Stop tidak mencoba menghapus teks tambahan setelah berhenti. Hasil akhir persis berlaku untuk sesi selesai dengan fokus dan isi tujuan tidak diubah, serta koreksi otomatis tujuan tidak mengubah teks.

## Jeda alami

Sakelar Jeda alami aktif secara default: tambahan jeda 2–5 detik setelah 5–12 kata (jarak diacak kembali), atau saat berganti paragraf. Tidak ada jeda baca tambahan setelah karakter terakhir. Jeda ini terpisah dari variasi ritme antarhuruf dan tanda baca yang selalu tersedia. Matikan sakelar jika ingin hanya ritme dasar.

Waktu koreksi dan jeda baca menambah durasi di luar target WPM dasar. Karena itu WPM aktual bisa lebih rendah. Sisa waktu setelah persiapan dihitung dari seluruh urutan tombol, koreksi dan jeda; perkiraan sebelum Mulai masih berdasarkan panjang teks dan tempo dasar. Saat jeda baca, app menampilkan status Jeda alami dan memakai timer tanpa loop menunggu. Jeda/Stop tetap dapat digunakan.

## Latihan lokal

Pilih Latihan. Maksimal 600 karakter dari awal teks dipakai; teks kosong memakai contoh bawaan. Latihan menggunakan planner, scheduler, metrik, dan kontrol pause/stop yang sama, lalu menampilkan hasil di dalam app. Countdown latihan satu detik. Selesai latihan, hasil dibandingkan secara persis dengan sumber setelah normalisasi.

Latihan tidak membutuhkan izin keyboard dan tidak mengirim event ke aplikasi lain. Hasil latihan tidak membuktikan kompatibilitas keyboard pada situs atau aplikasi tujuan.

## Keyboard native dan pengaman

Kode tombol dan modifier Shift/Option dipetakan dari layout keyboard aktif sebelum countdown. Setiap tekanan mempunyai pelepasan, termasuk ketika sesi dijeda, dihentikan, atau aplikasi ditutup. Pengiriman memakai event stream macOS; tidak memakai Unicode override, paste ke tujuan, ekstensi, DOM, atau pembacaan identitas/isi input di aplikasi lain.

Ketik hanya memantau proses aplikasi aktif melalui NSWorkspace. Jika aplikasi berubah, layout berubah, izin dicabut, atau Mac tidak aktif, proses dijeda. Fokuskan kembali aplikasi/input semula dan tekan ⌘⌥P. Perubahan layout memerlukan pemilihan kembali layout semula, atau Stop lalu Mulai untuk memetakan ulang teks.

Perpindahan kolom, tab, atau jendela dalam aplikasi yang sama tidak terdeteksi. Pastikan fokus tetap pada input yang benar. Pemeriksaan aplikasi dan pengiriman event tidak atomik; perpindahan sangat berdekatan dengan pengiriman tetap bisa memengaruhi tujuan. Aplikasi yang ditutup dan dibuka ulang memerlukan Stop dan Mulai agar proses baru dipilih.

Pilih layout langsung seperti ABC atau U.S.; IME belum didukung. Seluruh teks diperiksa sebelum mulai. Versi ini mendukung karakter yang dapat dihasilkan dengan satu tombol, termasuk Shift/Option. Emoji dan rangkaian dead key (misalnya é pada layout U.S.) ditolak, agar Stop tidak meninggalkan komposisi aksen yang belum selesai. é dapat dipakai jika layout aktif menyediakan satu tombol untuk karakter itu. Tidak ada fallback Unicode tersembunyi. Bentuk Unicode yang tidak persis sama dengan keluaran layout juga ditolak.

## Perilaku teks

- Baris baru menjadi spasi secara default. Jeda paragraf tetap dikenali.
- Kirim Enter hanya untuk input banyak baris; Enter dapat mengirim pesan atau formulir.
- Tab selalu menjadi empat spasi. Karakter kontrol C0/C1 selain newline dan tab dihapus.
- Mode eksternal dibatasi karakter yang tersedia sebagai satu tombol pada layout aktif. Latihan lokal tetap mendukung Unicode/emoji. Gabungan di atas 20 unit UTF-16 ditolak sebelum mulai.
- Typo opsional dikoreksi dengan Backspace asli. Koreksi otomatis, smart quotes, penambahan titik dari dua spasi, dan auto-indent di aplikasi tujuan dapat mengubah hasil; app tidak mengubah pengaturan tujuan.
- Command/Control/Option/Shift yang ditekan atau Caps Lock aktif membuat sesi jeda. Lepaskan modifier/matikan Caps Lock, lalu lanjutkan.

## Portabilitas dan build

Satu Ketik.app untuk Apple Silicon dan Intel, macOS 13+. Tidak bergantung pada folder source. Izin tetap diberikan sendiri pada setiap Mac, dan mungkin perlu diperbarui setelah build berubah.

Build ditandatangani ad hoc, belum menggunakan Developer ID/notarization Apple. Ikuti [petunjuk resmi Apple](https://support.apple.com/en-us/102445) jika ingin membuka build yang belum diverifikasi Apple. Event tetap sintetis; tidak ada jaminan diterima semua input atau tidak terdeteksi situs.

Dengan Xcode Command Line Tools, jalankan `bash build.sh`. Skrip menjalankan tes logika, pemetaan keyboard, dan scheduler, membuat dua arsitektur, menggabungkan bundle universal, lalu memeriksa tanda tangan. Hasil di dist/Ketik.app; path tujuan dapat diberikan sebagai argumen.

## Verifikasi versi ini

Tes mencakup 3.200 rencana acak dengan typo/koreksi, perlindungan teks awal, batas jumlah dan mode 0, jeda baca 2–5 detik, pause/stop saat koreksi belum selesai, normalisasi, Unicode/emoji, teks 105.000 karakter, batas grapheme, state sesi, penguncian proses, target tetap 15/50/150 WPM, rentang tempo adaptif, metrik sepuluh detik, pengecualian jeda manual, hasil latihan persis, pause/resume, stop/restart, pembatalan, dan akhir sesi setelah pelepasan tombol terakhir. Build universal dan tanda tangan ad hoc diperiksa.

Uji penerima native pada layout ABC: 68 karakter huruf besar/kecil, angka, simbol, Enter, dan Option ©®™ cocok persis dalam UTF-16. Penerima mencatat 68 keyDown, 68 keyUp, 38 kode tombol berbeda, modifier dilepas. Validasi emoji menolak seluruh sesi sebelum ada ketikan. Uji adaptif dan normalisasi menghasilkan 128 karakter yang cocok persis serta 128 pasangan tombol turun/naik. Uji jeda/lanjut tidak kehilangan atau menggandakan karakter; seluruh karakter event cocok, meskipun koreksi otomatis penerima sempat mengubah dua spasi menjadi titik. Dengan auto-titik penerima dimatikan hanya dalam proses uji, hasil teks cocok. Uji Stop berhenti pada 31 karakter dan tidak menghasilkan event lanjutan; semua tombol/modifier sudah dilepas. Pemetaan U.S./Dvorak/German diuji tanpa mengubah layout sistem. Eksekusi pada hardware Intel, seluruh layout, dan kompatibilitas semua aplikasi belum diuji. Tidak ada tes browser/DOM pada jalur native versi ini.

Detail pengujian versi 1.4 ada di [VERIFIKASI.md](VERIFIKASI.md). Rilis melalui tag GitHub menjalankan tes dan build ulang sebelum publikasi.
