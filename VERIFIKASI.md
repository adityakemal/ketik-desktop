# Verifikasi Ketik 1.4.0

Diuji 12 Desember 2026, macOS 27.0.1 pada Apple Silicon. Aplikasi universal ARM64/x86_64 untuk macOS 13+. Tanpa dependensi pihak ketiga atau layanan jaringan.

| Pemeriksaan | Hasil |
|---|---|
| 3.200 rencana acak | Semua hasil akhir persis dalam UTF-16. Mencakup typo awal/akhir, huruf tertukar, mode 0, batas jumlah, kata pendek, angka/simbol, Unicode latihan dan teks kosong. |
| Batas Backspace | Pada setiap langkah, penghapusan hanya menyentuh huruf salah yang dibuat sesi; teks sentinel sebelum sesi selalu utuh. Tidak menghapus baris baru, emoji atau tanda baca. |
| Native: typo 3–4 + jeda | Sesi memilih 3 typo. Teks akhir 150 karakter persis, 156 pasangan tombol turun/naik, 3 Backspace, jeda antar-ketikan 3,277 dan 4,639 detik. Termasuk paragraf, case, angka dan tanda baca. |
| Native: typo 0, jeda baca mati | Teks akhir 150 karakter persis, 150 pasangan tombol turun/naik dan 0 Backspace. |
| Jeda/lanjut saat typo | Scheduler nyata dijeda sebelum koreksi; output diam selama jeda, lalu lanjut sampai hasil persis. |
| Stop saat typo | Tidak ada ketikan/penghapusan setelah Stop. Pesan menjelaskan koreksi belum selesai, sehingga pengguna memeriksa ujung teks. |
| Keyboard native | Pemetaan U.S./Dvorak/German, Shift/Option dan pelepasan modifier lulus. Mode eksternal menolak karakter yang tidak tersedia sebelum mengirim apa pun. |
| Regresi | Normalisasi, Unicode latihan, tempo 15/50/150 WPM, adaptif, metrik 10 detik, stop/restart, pembatalan, ETA dan pelepasan tombol terakhir lulus. |
| Performa debug | 116.000 karakter dengan koreksi/jeda disiapkan sekitar 0,30 detik; rencana hanya 116.006 aksi untuk 3 typo dan 3.999 jeda. |
| Performa optimasi | Tahap planner 116.000 karakter sekitar 0,16 detik. Seluruh executable benchmark 0,72 detik; maksimum RSS 21,3 MiB, 0 swap. Angka ini milik benchmark planner, bukan total RAM GUI. |
| Kemasan | Metadata dan tanda tangan ad hoc diperiksa. Bundle universal untuk Apple Silicon/Intel. ZIP diuji integritas dan hasil ekstraknya. |

Penerima native hanya merekam teks/event miliknya sendiri, dengan auto-titik/koreksi otomatis dimatikan dalam proses uji. Fixture dan catatan per tombol tidak disertakan dalam aplikasi. Pengaturan global macOS dan aplikasi tujuan tidak diubah. Uji UI dilakukan melalui kontrol native; aplikasi tidak memakai ekstensi atau DOM.

Planner memakai satu lintasan untuk memilih paling banyak empat kata dengan reservoir sampling, array aksi sepanjang teks ditambah maksimal 16 aksi koreksi, dan scheduler satu langkah berikutnya. Jeda baca menambah waktu pada aksi yang sama tanpa loop menunggu atau ribuan timer. Perencanaan dilakukan di latar belakang dan bisa dibatalkan. Tidak menambah library/runtime/driver.

## Batasan

Ketik memantau proses aplikasi aktif, tanpa membaca identitas/isi kolom. Fokus antar kolom/tab/jendela pada aplikasi yang sama harus dijaga. Jangan mengedit teks atau memindahkan kursor selama sesi, terutama saat koreksi.

Hasil persis teruji untuk sesi selesai dan tujuan yang tidak mengubah teks. Autocorrect, smart quotes, penambahan titik, auto-indent atau aturan input tujuan dapat mengubah hasil. Stop di tengah koreksi sengaja tidak mengirim Backspace tambahan; typo sementara dapat tertinggal.

Emoji, IME dan rangkaian dead key belum didukung pada mode eksternal. Typo hanya pada kata Latin A–Z/a–z minimal tiga huruf; aksara lain tetap diketik tanpa typo jika tersedia pada layout. Caps Lock harus mati. Intel belum diuji pada hardware fisik dan shortcut global belum diuji ulang dengan keyboard fisik pada versi ini. Event tetap sintetis; tidak ada jaminan semua tujuan menerima input atau situs tidak mendeteksinya.
