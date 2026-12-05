# NEXT
Slice berikutnya: A1 — klasifikasi commit munch
Prasyarat: S0 selesai (data inventaris sudah di-commit)
Commit dasar: (diisi otomatis saat S0 ditandai selesai)

## Yang sudah terjadi
- S0: inventory.sh, CONTEXT.md, PROGRESS.md, NEXT.md dibuat dan inventaris dijalankan.
- Belum diverifikasi: isi munch-vs-alioth-names.txt (banyak NONE karena prefiks munch_) perlu dilihat.

## Tugas A1
Tempel isi docs/migration/CONTEXT.md, lalu docs/migration/data/munch-commits.txt
dan munch-numstat.txt. Klasifikasikan tiap commit munch sebagai dari-alioth,
asli-munch, atau bawaan-HakiOS, dan masukkan ke kelompok A (khusus K40S),
B (perbaikan yang mungkin berguna untuk K40), atau C (tidak dimigrasi).
Keluaran: docs/migration/COMMITS.md. Selesai bila semua commit terlabel.

## Batasan
Hanya sunting docs/migration/. Jangan baca file kode.

## Prompt pembuka (siap tempel setelah CONTEXT.md)
Kerjakan slice A1 persis seperti deskripsinya. Di akhir: beri entri PROGRESS.md,
tulis ulang NEXT.md untuk slice berikutnya, dan sebutkan apa yang tidak kamu verifikasi.
