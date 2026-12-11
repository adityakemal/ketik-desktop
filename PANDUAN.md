# Ketik 1.1

Aplikasi macOS kecil untuk mengirim teks sebagai ketikan satu per satu, dengan ritme bervariasi. Offline, tanpa Bun/Node, akun, atau instalasi dependensi. Teks hanya disimpan di memori selama aplikasi terbuka.

## Pakai aplikasi

1. Buka **Ketik.app**. Simpan di lokasi tetap sebelum memberikan izin.
2. Klik **Buka pengaturan**, lalu aktifkan **Ketik** di **System Settings → Privacy & Security → Accessibility**. Jika belum terdaftar, gunakan tombol **+** dan pilih Ketik.app. Izin harus diberikan sendiri oleh pengguna.
3. Kembali ke Ketik, klik **Cek izin**, lalu tempel teks ke editor.
4. Pilih kecepatan. Klik **Mulai**, lalu klik input tujuan dalam hitung mundur **5 detik**.
5. **⌘⌥P** untuk jeda/lanjut; **⌘⌥.** untuk stop. Saat lanjut ada hitung mundur 5 detik agar sempat kembali ke input. Setelah stop, Mulai mengirim ulang dari awal.

Saat pindah aplikasi, Ketik otomatis jeda dan tetap mengunci aplikasi tujuan semula. Kembali ke aplikasi tersebut, pilih input yang benar, lalu tekan **⌘⌥P**. Jika aplikasi tujuan sudah ditutup dan dibuka ulang, gunakan Stop lalu Mulai untuk memilih proses baru.

## Perilaku teks

- Default: baris baru menjadi spasi agar tidak mengirim pesan/formulir.
- Aktifkan **Kirim Enter untuk baris baru** hanya untuk editor yang mendukung banyak baris. Enter dapat mengirim pesan pada aplikasi chat.
- Tab selalu menjadi empat spasi agar tidak memindahkan fokus. Karakter kontrol C0/C1 selain baris baru dan tab dihapus.
- Mendukung teks Unicode, aksen, dan emoji. Gabungan Unicode lebih dari 20 unit UTF-16 ditolak sebelum mulai.
- Target tempo memakai konvensi lima karakter per kata dan mencakup semua jeda otomatis. Hitung mundur, jeda manual, dan keterlambatan sistem tidak termasuk WPM. Perkiraan durasi awal menyertakan hitung mundur lima detik.
- Ritme mencampurkan ketikan lancar dengan jeda yang lebih panjang secara probabilistik, terutama di batas kata, kalimat, dan paragraf. Tempo berubah ringan selama beberapa kata; tanda baca tidak selalu memicu jeda.
- Jeda paragraf tetap dipertahankan ketika baris baru dikirim sebagai spasi. Spasi atau baris kosong berturut-turut mendapat satu peluang jeda di akhir rangkaiannya.
- Durasi tahan tombol bervariasi terpisah dari jarak antarketikan, dengan rata-rata simulasi sekitar 110 ms pada 50 WPM. Pada transisi cepat, durasi tahan dipendekkan agar tombol selalu dilepas sebelum ketikan berikutnya.
- Rencana seluruh jeda dikalibrasi terhadap target tempo sebelum mulai. Parameter probabilitas dan rentang jeda merupakan pendekatan simulasi yang perlu kalibrasi, bukan standar universal manusia. Teks tetap sesuai sumber tanpa typo buatan.
- Saat tombol Command, Option, Control, atau Shift sedang ditekan, proses dijeda. Shortcut lanjut memberi waktu untuk melepas tombol tersebut.

## Batasan

Progres menunjukkan karakter **dikirim**, bukan konfirmasi bahwa aplikasi tujuan menerimanya. Periksa hasil di tujuan. Input yang menolak event sintetis, menggunakan keyboard mentah, atau menerapkan proteksi khusus mungkin tidak kompatibel. Ini tidak menjamin ketikan dianggap berasal dari manusia.

Pengaman mendeteksi pergantian **aplikasi**, bukan pergantian tab atau input di dalam aplikasi yang sama. Hindari mengubah fokus input selama mengetik. Pengaturan auto-capitalization, smart quotes, auto-indent, atau autocorrect di aplikasi tujuan juga dapat mengubah hasil.

## Portabilitas

Satu bundle **Ketik.app**, universal **Apple Silicon + Intel**, target **macOS 13 atau lebih baru**. Bisa dipindahkan lewat ZIP/USB dan tidak bergantung pada folder source. Setiap Mac tetap memerlukan izin Accessibility sendiri. Setelah memindahkan atau membangun ulang aplikasi, izin mungkin perlu diaktifkan ulang.

Build lokal ditandatangani **ad hoc**; belum memakai Developer ID atau notarization Apple. Cocok untuk penggunaan lokal; distribusi publik memerlukan penandatanganan dan notarization tersendiri. Build ARM dan Intel berhasil dikompilasi; eksekusi Intel belum diuji pada hardware Intel.

## Build dari source

Memerlukan macOS dan Xcode Command Line Tools. Tidak menggunakan package manager atau library pihak ketiga.

```sh
bash build.sh
```

Tes logika dijalankan dahulu; aplikasi dihasilkan di `dist/Ketik.app`. Tujuan khusus dapat diberikan sebagai argumen: `bash build.sh /path/tujuan`.

`TypingCore.swift` berisi normalisasi, state sesi, dan ritme; `Ketik.swift` berisi UI native, shortcut global Carbon, dan pengiriman event Core Graphics. Tidak meminta izin Input Monitoring atau akses jaringan.

## Verifikasi versi ini

Tes otomatis mencakup normalisasi, Unicode/emoji, teks 105.000 karakter, penolakan grapheme terlalu panjang, penguncian proses tujuan, jeda/lanjut, stop/mulai ulang, klasifikasi jeda, variasi probabilistik, serta target keseluruhan 15/50/150 WPM. Simulasi berulang pada target 50 WPM menghasilkan median sekitar 212 ms, p95 sekitar 364 ms, jeda maksimum sekitar 2,36 detik, dan rata-rata durasi tahan 110 ms; hasil tiap sesi akan berbeda. Ini verifikasi rencana waktu, bukan pengukuran ketikan yang diterima aplikasi tujuan.

Build universal 1.1 dan tanda tangan ad hoc diperiksa. Aplikasi baru berhasil dibuka di Apple Silicon dan tampilan serta pemulihan teks diperiksa. Pada mesin ini izin Accessibility menjadi tidak aktif setelah pembaruan, sehingga ketikan lintas aplikasi versi 1.1 belum diuji end-to-end. Aktifkan ulang Ketik pada pengaturan Accessibility (matikan lalu nyalakan kembali jika sudah terdaftar), lalu klik **Cek izin**. Jika tetap gagal, hapus entri Ketik dari daftar Accessibility dan tambahkan kembali Ketik.app yang baru diunduh atau dibangun.
