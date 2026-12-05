# NEXT
Slice berikutnya: A2 — peta gerbang board
Prasyarat: A1 DONE (COMMITS.md sudah di-commit)
Commit dasar: ef6e85d7 (branch redmi-k40s); setelahnya hanya boleh commit penanda yang menyentuh docs/migration/

## Yang sudah terjadi
- A1: COMMITS.md, 55 commit terlabel dari subjek saja (A=26, B=9, C=20).
- Belum diverifikasi: asal commit (isi pesan), munch-vs-alioth-names.txt.

## Tugas A2
Tempel CONTEXT.md, lalu hasil (jumlah baris dulu dengan `| wc -l`, potong ±40 baris):
`git grep -n 'hakios_soc_is\|hakios_board_' main` dan
`git grep -n 'hakios_soc_is\|hakios_board_' redmi-k40s`.
Petakan tiap gerbang pemilihan perangkat: file:baris, perangkat yang dipilih,
usulan penyatuan ke /chosen hakios-board. Keluaran: docs/migration/GATES.md.
Selesai bila semua gerbang dari kedua grep terdaftar.

## Batasan
Hanya sunting docs/migration/. Kode hanya dari potongan yang saya tempel.

## Prompt pembuka (siap tempel setelah CONTEXT.md)
Kerjakan slice A2 persis seperti deskripsinya. Di akhir: beri entri PROGRESS.md,
tulis ulang NEXT.md untuk slice berikutnya, dan sebutkan apa yang tidak kamu verifikasi.
