# NEXT
Slice berikutnya: A3 — peta file munch -> alioth
Prasyarat: A1 DONE, A2 DONE (GATES.md sudah di-commit)
Commit dasar: c1e68a9b (branch redmi-k40s); setelahnya hanya boleh commit penanda yang menyentuh docs/migration/

## Yang sudah terjadi
- A1: COMMITS.md, 55 commit terlabel dari subjek saja (A=26, B=9, C=20).
- A2: GATES.md. Munch: 50 titik hakios_soc_is. Alioth: 58 baris hakios_board_* (K40 43, Mi 10 15). Usulan U1-U6 dan risiko R1-R4 belum diuji.
- Belum diverifikasi: asal commit (isi pesan); implementasi hakios_soc_is dan hakios_board_is_alioth/kona_name; gerbang tersirat umi/umi_a650; baris alioth-gates.txt 1,6,7,9 dan munch-gates.txt 2,3,5,14,52,55.

## Tugas A3
Tempel CONTEXT.md, GATES.md, lalu (angka dulu, potong ±40 baris):
`wc -l docs/migration/data/munch-vs-alioth-names.txt` dan `head -40` file itu;
`sed -n '1p;6,7p;9p' docs/migration/data/alioth-gates.txt`;
`sed -n '2,3p;5p;14p;52p;55p' docs/migration/data/munch-gates.txt`;
`git show origin/main:drivers/core/hakios.version.c | sed -n '35,70p'`;
`git show redmi-k40s:devices/redmi-k40/overlays/xnu/files/bsd/dev/hakios.board.c | sed -n '70,105p'`;
`git grep -n -w 'umi\|umi_a650' redmi-k40s -- devices/redmi-k40 | wc -l`, lalu `| head -40`.
Petakan tiap file yang disentuh patch munch ke padanannya di overlay K40 (devices/redmi-k40/), file bersama,
atau tandai "baru". Entri NONE di munch-vs-alioth-names.txt ditelusuri dengan membuang prefiks munch_.
Tutup juga pertanyaan terbuka GATES.md bagian 6 bila potongannya cukup.
Keluaran: docs/migration/FILEMAP.md. Selesai bila semua baris names.txt terpetakan atau ditandai baru.

## Batasan
Hanya sunting docs/migration/. Kode hanya dari potongan yang saya tempel.

## Prompt pembuka (siap tempel setelah CONTEXT.md)
Kerjakan slice A3 persis seperti deskripsinya. Di akhir: beri entri PROGRESS.md,
tulis ulang NEXT.md untuk slice berikutnya, dan sebutkan apa yang tidak kamu verifikasi.
