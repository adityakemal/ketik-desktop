# Ketik

Ketik 1.4 mengetik teks panjang ke aplikasi lain dengan ritme alami, typo opsional, dan koreksi otomatis. Aplikasi native macOS yang kecil, portable, dan bekerja offline—tanpa Bun, Node, akun, atau instalasi dependensi.

## Download aplikasi

**[Download Ketik untuk macOS — ZIP portable](https://github.com/adityakemal/ketik-desktop/releases/latest/download/Ketik-macOS.zip)**

[Lihat semua versi dan catatan rilis](https://github.com/adityakemal/ketik-desktop/releases) · [Panduan lengkap](PANDUAN.md)

Memerlukan **macOS 13 atau lebih baru**. Satu aplikasi mendukung **Apple Silicon dan Intel**. Ekstrak ZIP untuk mendapatkan `Ketik.app`; tidak perlu build source.

## Cara pakai

1. Ekstrak `Ketik-macOS.zip`, lalu pindahkan `Ketik.app` ke Applications atau lokasi tetap pilihanmu.
2. Buka aplikasi. Aktifkan **Ketik** di **System Settings → Privacy & Security → Accessibility** (pada macOS 27.0–27.2 bernama **Device Control and Data Access**), lalu klik **Cek izin** di aplikasi.
3. Tempel teks panjang dan atur target kecepatan.
4. Klik **Mulai · 5 detik**, lalu fokuskan input tujuan. Atau fokuskan input lebih dahulu dan tekan **⌘⌥Return**; Ketik menyimpan aplikasi tujuan saat shortcut ditekan, lalu mulai setelah **3 detik**.
5. Gunakan **⌘⌥P** untuk jeda/lanjut dan **⌘⌥.** untuk stop.

Ketik otomatis jeda saat berpindah aplikasi, layout berubah, atau tombol modifier/Caps Lock aktif. Fokus antar kolom atau tab dalam aplikasi yang sama tidak dipantau. Setelah Stop, Mulai mengetik ulang dari awal. Setelah Jeda, Lanjut meneruskan posisi terakhir dengan hitung mundur tiga detik.

## Yang tersedia

- **Tempo adaptif**: target per frasa berubah perlahan dalam kisaran ±20% dari slider (dibatasi 15–150 WPM). Matikan untuk target rata-rata tetap; jeda antarhuruf tetap bervariasi.
- **WPM terukur dan sisa waktu**: kecepatan dihitung dari ketikan selama maksimal sepuluh detik aktif terakhir, termasuk jeda otomatis. Countdown dan jeda manual dikecualikan; pengukuran mulai tampil setelah satu detik.
- **Latihan lokal**: pilih Latihan untuk melihat maksimal 600 karakter mengetik di dalam app, tanpa izin keyboard. Teks kosong memakai contoh bawaan. Hasil dibandingkan dengan teks yang sudah dinormalisasi.
- **Mulai dari input tujuan** lewat ⌘⌥Return, tanpa kembali mengeklik jendela Ketik.
- **Keyboard native**: kode tombol dan Shift/Option dipetakan dari layout aktif, dengan pasangan tombol turun/naik. Tidak memakai ekstensi, DOM, clipboard tujuan, atau pembacaan input aplikasi lain.
- Seluruh teks diperiksa sebelum countdown. Karakter yang memerlukan emoji, IME, atau rangkaian dead key ditolak dengan petunjuk; tidak ada penggantian atau fallback Unicode diam-diam. Aksen yang tersedia sebagai satu tombol pada layout aktif didukung.
- **Typo opsional**: pilihan tombol 0, 1–2, 2–3, atau 3–4 per sesi. Jumlah dan kata dipilih acak, maksimal satu typo per kata. Huruf awal/akhir memakai tetangga fisik sesuai layout, atau dua huruf akhir tertukar; Backspace segera mengoreksinya. Default 0. Teks pendek dibatasi kata yang memenuhi syarat.
- **Jeda alami**: satu sakelar untuk jeda 2–5 detik setelah 5–12 kata atau paragraf. Aktif secara default. Durasi koreksi dan jeda baca menambah waktu di luar target WPM; ETA setelah persiapan memasukkannya.
- Teks hanya berada di memori selama aplikasi terbuka.
- Baris baru menjadi spasi secara default. Opsi Enter tersedia untuk input banyak baris; Tab selalu menjadi empat spasi.
- Pengunci aplikasi tujuan, shortcut global, dan progres karakter yang dikirim.

## Pertama kali dibuka

Build ini ditandatangani **ad hoc**, belum memakai Developer ID atau notarization Apple. Jika macOS memblokir pembukaan dan kamu sudah memeriksa serta mempercayai aplikasinya, ikuti opsi **Open Anyway** di **System Settings → Privacy & Security**. Lihat [panduan resmi Apple](https://support.apple.com/en-us/102445).

Setiap Mac perlu memberikan izin Accessibility sendiri. Setelah pembaruan, izin mungkin perlu dimatikan lalu dinyalakan kembali. Ketik tetap mengirim event sintetis; beberapa input dapat menolaknya. Progres mengukur karakter dikirim, bukan konfirmasi penerimaan. Jangan pindahkan kursor atau mengedit teks saat sesi berjalan, terutama saat typo aktif. Jeda mempertahankan urutan koreksi; Stop tidak mengirim Backspace tambahan dan bisa menyisakan typo jika koreksi belum selesai. Ketik hanya memeriksa proses aplikasi aktif melalui macOS; tidak membaca identitas atau isi input tujuan. Pergantian fokus dan pengiriman event tidak atomik; tetap perhatikan input tujuan. Caps Lock harus mati, dan lepaskan Command/Control/Option/Shift saat proses berjalan. Jika izin yang sudah aktif tidak terbaca setelah update, hapus entri Ketik dari daftar izin lalu tambahkan kembali Ketik.app yang baru.

## Build dari source

Memerlukan macOS dan Xcode Command Line Tools. Dari folder source, jalankan:

```sh
bash build.sh
```

Skrip menjalankan tes, membangun ARM64 dan x86_64, membuat satu bundle universal, dan memeriksa tanda tangan. Hasilnya `dist/Ketik.app`. Untuk tujuan lain: `bash build.sh /path/tujuan`.

| File | Fungsi |
|---|---|
| `Ketik.swift` | Tampilan native macOS |
| `TypingController.swift` | Persiapan latar belakang, scheduler, latihan, WPM aktual, dan pengiriman event |
| `NativeKeyboard.swift` | Pemetaan layout dan kode tombol/modifier, validasi karakter, pelepasan event |
| `KeyboardTests.swift` | Tes pemetaan U.S./Dvorak/German, modifier, dan karakter tidak didukung |
| `GlobalHotkeys.swift` | Shortcut Carbon tanpa Input Monitoring |
| `TypingPlan.swift` | Rencana typo/koreksi dan jeda baca, dengan sampling kata berbatas memori |
| `PlanTests.swift` | 3.200 rencana acak: hasil persis, batas Backspace, jumlah typo, dan performa |
| `TypingCore.swift` | Normalisasi teks, state sesi, dan perencanaan ritme |
| `Tests.swift` | Tes state, Unicode, tempo tetap/adaptif, dan metrik |
| `ControllerTests.swift` | Tes scheduler nyata: latihan, pause/resume, stop, restart, dan pembatalan |
| `Info.plist` | Metadata aplikasi |

Tes logika dan pengendali scheduler dijalankan oleh build.sh sebelum build universal. Detail hasil validasi dan batasan ada di [panduan](PANDUAN.md#verifikasi-versi-ini). Aplikasi ini tetap menghasilkan event sintetis dan tidak menjamin ketikannya tidak terdeteksi oleh situs.

## Rilis GitHub

Push tag versi (contoh `v1.4.0`) menjalankan workflow macOS: seluruh tes, build universal, kemasan ZIP/source, checksum, lalu GitHub Release. Versi tag harus cocok dengan Info.plist. Workflow hanya menerbitkan jika semua pemeriksaan lulus. Aplikasi tetap offline; workflow ini hanya untuk pengembang yang membuat rilis.
