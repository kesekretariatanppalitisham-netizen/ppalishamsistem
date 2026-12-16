-- Pembaruan PPAI-2.5: muat data lebih ringan (gambar logo/tanda tangan/stempel hanya dimuat saat diperlukan).
-- Jalankan SEKALI di Supabase → SQL Editor → New query → tempel → Run.
-- Tidak mengubah tabel maupun isi data; hanya mengganti fungsi pembaca data.
-- PENTING: pasang dulu kode aplikasi versi PPAI-2.5 di GitHub/Vercel, baru jalankan skrip ini.

create or replace function public.erapor_muat_pp(opsi jsonb)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with per as (
    select array(select jsonb_array_elements_text(coalesce(opsi->'periode', '[]'::jsonb)))
        || array(select x.id from (select b.data->>'ID' as id from erapor_baris b where b.sheet = 'Periode'
                                    order by (b.data->>'Aktif' = 'Ya') desc, b.data->>'TahunPelajaran' desc limit 2) x) as ids
  ), th as (
    select array(select jsonb_array_elements_text(coalesce(opsi->'tahun', '[]'::jsonb)))
        || array(select b.data->>'Nilai' from erapor_baris b where b.sheet = 'Config' and b.data->>'Kunci' = 'tahunAktif') as ids
  ), pilih as (
    select b.sheet, b.rid, b.urut, b.data from erapor_baris b
     where b.sheet not in ('Pengajuan', 'Program', 'Monitoring', 'Log', 'Aset')
    union all
    -- Gambar (logo/ttd/stempel) hanya bila diminta: opsi.aset = true (semua) atau ["logo", ...]
    select b.sheet, b.rid, b.urut, b.data from erapor_baris b
     where b.sheet = 'Aset' and (opsi->'aset' = 'true'::jsonb
        or (jsonb_typeof(opsi->'aset') = 'array' and b.data->>'Kunci' in (select jsonb_array_elements_text(opsi->'aset'))))
    union all
    select b.sheet, b.rid, b.urut, b.data from erapor_baris b
     where b.sheet = 'Pengajuan' and (coalesce((opsi->>'semua')::boolean, false) or b.data->>'PeriodeID' = any(array(select unnest(per.ids) from per)))
    union all
    select b.sheet, b.rid, b.urut, b.data from erapor_baris b
     where b.sheet in ('Program', 'Monitoring') and (coalesce((opsi->>'semua')::boolean, false) or b.data->>'Tahun' = any(array(select unnest(th.ids) from th)))
    union all
    select * from (select b.sheet, b.rid, b.urut, b.data from erapor_baris b
     where b.sheet = 'Log' and coalesce((opsi->>'log')::boolean, false) order by b.diubah desc limit 500) l
  )
  select jsonb_build_object(
    'kepala', coalesce((select jsonb_object_agg(k.sheet, k.kolom) from erapor_kepala k), '{}'::jsonb),
    'baris',  coalesce((select jsonb_agg(jsonb_build_array(p.sheet, p.rid, p.data) order by p.sheet, p.urut, p.rid) from pilih p), '[]'::jsonb),
    'foto',   true,
    'kv',     coalesce((select jsonb_object_agg(v.kunci, v.nilai) from erapor_kv v where v.kedaluwarsa > now()), '{}'::jsonb)
  );
$$;

revoke all on function public.erapor_muat_pp(jsonb) from public, anon, authenticated;
grant execute on function public.erapor_muat_pp(jsonb) to service_role;
