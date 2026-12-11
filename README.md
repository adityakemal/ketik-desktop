# Ketik

Ketik teks panjang ke aplikasi lain dengan ritme alami. Aplikasi native macOS yang kecil, portable, dan bekerja offline—tanpa Bun, Node, akun, atau instalasi dependensi.

## Download aplikasi

**[Download Ketik untuk macOS — ZIP portable](https://github.com/adityakemal/ketik-desktop/releases/latest/download/Ketik-macOS.zip)**

[Lihat semua versi dan catatan rilis](https://github.com/adityakemal/ketik-desktop/releases) · [Panduan lengkap](PANDUAN.md)

Memerlukan **macOS 13 atau lebih baru**. Satu aplikasi mendukung **Apple Silicon dan Intel**. Ekstrak ZIP untuk mendapatkan `Ketik.app`; tidak perlu build source.

## Cara pakai

1. Ekstrak `Ketik-macOS.zip`, lalu pindahkan `Ketik.app` ke Applications atau lokasi tetap pilihanmu.
2. Buka aplikasi. Aktifkan **Ketik** di **System Settings → Privacy & Security → Accessibility**, lalu klik **Cek izin** di aplikasi.
3. Tempel teks panjang dan atur target kecepatan.
4. Klik **Mulai**, lalu klik input tujuan selama hitung mundur **5 detik**.
5. Gunakan **⌘⌥P** untuk jeda/lanjut dan **⌘⌥.** untuk stop.

Ketik otomatis jeda saat berpindah aplikasi. Setelah Stop, Mulai akan mengetik ulang dari awal.

## Yang tersedia

- Ritme bervariasi dengan jeda berdasarkan kata, kalimat, dan paragraf; target WPM memperhitungkan jeda otomatis.
- Unicode, aksen, dan emoji; tanpa typo buatan. Teks hanya berada di memori selama aplikasi terbuka.
- Baris baru menjadi spasi secara default. Opsi Enter tersedia untuk input banyak baris; Tab selalu menjadi empat spasi.
- Pengunci aplikasi tujuan, shortcut global, dan progres karakter yang dikirim.

## Pertama kali dibuka

Build ini ditandatangani **ad hoc**, belum memakai Developer ID atau notarization Apple. Jika macOS memblokir pembukaan dan kamu sudah memeriksa serta mempercayai aplikasinya, ikuti opsi **Open Anyway** di **System Settings → Privacy & Security**. Lihat [panduan resmi Apple](https://support.apple.com/en-us/102445).

Setiap Mac perlu memberikan izin Accessibility sendiri. Setelah pembaruan, izin mungkin perlu dimatikan lalu dinyalakan kembali. Ketik tetap mengirim event sintetis; beberapa input dapat menolaknya. Progres mengukur karakter dikirim, bukan konfirmasi penerimaan. Pengaman fokus berlaku antar-aplikasi; perpindahan tab atau input dalam aplikasi yang sama perlu diperhatikan sendiri.

## Build dari source

Memerlukan macOS dan Xcode Command Line Tools. Dari folder source, jalankan:

```sh
bash build.sh
```

Skrip menjalankan tes, membangun ARM64 dan x86_64, membuat satu bundle universal, dan memeriksa tanda tangan. Hasilnya `dist/Ketik.app`. Untuk tujuan lain: `bash build.sh /path/tujuan`.

| File | Fungsi |
|---|---|
| `Ketik.swift` | UI, izin Accessibility, shortcut, pengiriman event keyboard |
| `TypingCore.swift` | Normalisasi teks, state sesi, dan perencanaan ritme |
| `Tests.swift` | Tes state, Unicode, teks panjang, dan target tempo |
| `Info.plist` | Metadata aplikasi |

Build universal dan simulasi 15/50/150 WPM sudah diverifikasi. Aplikasi dibuka di Apple Silicon; eksekusi Intel dan pengiriman lintas aplikasi versi 1.1 belum diuji end-to-end. Detailnya ada di [panduan](PANDUAN.md#verifikasi-versi-ini).
