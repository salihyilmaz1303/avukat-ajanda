-- Avukat Ajanda: kurumsal (ofis) sunucu şeması. Supabase (PostgreSQL) için.
--
-- Güvenlik modeli
--  * Tablolar "ofis" şemasında durur ve istemciye hiç açılmaz (yetki verilmez,
--    RLS açık ve politikasızdır). İstemci yalnız aşağıdaki public işlevleri
--    çağırabilir; her işlev kimin çağırdığına bakıp yetkiyi kendisi denetler.
--  * Yönetici ofisin her kaydını görür. Kullanıcı yalnız kendisine atanan
--    dosyaların kayıtlarını ve kendi eklediği dosyasız kayıtları görür.
--    Ücret anlaşması ve tahsilatlar yalnız yöneticiye açıktır.
--  * Belgeler (PDF vb.) özel bir depoda durur; erişim aynı kurala bağlıdır.

create schema if not exists ofis;

create sequence if not exists ofis.surum_sirasi;

create table if not exists ofis.kurulum_kodlari (
  kod text primary key,
  kullanan uuid,
  kullanma timestamptz
);

create table if not exists ofis.ofisler (
  id uuid primary key default gen_random_uuid(),
  ad text not null check (length(ad) between 1 and 120),
  kuran uuid not null,
  olusturma timestamptz not null default now(),
  damga bigint not null default nextval('ofis.surum_sirasi')
);

create table if not exists ofis.uyeler (
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  kullanici uuid not null references auth.users (id) on delete cascade,
  ad text not null check (length(ad) between 1 and 120),
  eposta text not null default '',
  rol text not null check (rol in ('yonetici', 'kullanici')),
  aktif boolean not null default true,
  katilma timestamptz not null default now(),
  primary key (ofis_id, kullanici)
);
-- Bir hesap aynı anda tek ofiste çalışır.
create unique index if not exists uyeler_tek_ofis
  on ofis.uyeler (kullanici) where aktif;

create table if not exists ofis.davetler (
  id uuid primary key default gen_random_uuid(),
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  kod_ozeti bytea not null unique,
  rol text not null check (rol in ('yonetici', 'kullanici')),
  davet_eden uuid not null,
  son_kullanma timestamptz not null default now() + interval '7 days',
  kullanan uuid
);

create table if not exists ofis.kayitlar (
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  id text not null check (length(id) between 1 and 200),
  tur text not null check (tur in (
    'kisiler', 'dosyalar', 'durusmalar', 'isler', 'notlar', 'belgeler',
    'masraflar', 'tahsilatlar', 'gorusmeler', 'gorusmeSablonlari', 'ucretler')),
  dosya_id text,
  veri jsonb not null,
  dosya_adi text check (dosya_adi !~ '[/\\]' and dosya_adi <> ''),
  ekleyen uuid not null,
  guncelleyen uuid not null,
  guncelleme timestamptz not null default now(),
  surum bigint not null default nextval('ofis.surum_sirasi'),
  silindi boolean not null default false,
  primary key (ofis_id, id)
);
create index if not exists kayitlar_dosya on ofis.kayitlar (ofis_id, dosya_id);
-- Silinmişler dahil tek: başkasının belge adını kullanarak erişim alınamaz.
create unique index if not exists kayitlar_dosya_adi
  on ofis.kayitlar (ofis_id, dosya_adi) where dosya_adi is not null;

create table if not exists ofis.dosya_kisileri (
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  dosya_id text not null,
  kisi_id text not null,
  primary key (ofis_id, dosya_id, kisi_id)
);
create index if not exists dosya_kisileri_kisi
  on ofis.dosya_kisileri (ofis_id, kisi_id);

create table if not exists ofis.atamalar (
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  dosya_id text not null,
  kullanici uuid not null,
  atayan uuid not null,
  zaman timestamptz not null default now(),
  primary key (ofis_id, dosya_id, kullanici)
);

create table if not exists ofis.gorevler (
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  id text not null check (length(id) between 1 and 200),
  baslik text not null check (length(baslik) between 1 and 300),
  aciklama text not null default '',
  dosya_id text,
  kayit_id text, -- bağlı tebligat / süre kaydı (isler)
  atanan uuid not null,
  atayan uuid not null,
  son_gun date,
  durum text not null default 'yeni'
    check (durum in ('yeni', 'yapiliyor', 'kontrolde', 'iade', 'tamamlandi')),
  yanit text not null default '',
  olusturma timestamptz not null default now(),
  guncelleme timestamptz not null default now(),
  primary key (ofis_id, id)
);

create table if not exists ofis.tebligat_kararlari (
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  kayit_id text not null,
  karar text not null check (karar in ('devam', 'atandi')),
  atanan uuid,
  yapan uuid not null,
  zaman timestamptz not null default now(),
  primary key (ofis_id, kayit_id)
);

create table if not exists ofis.bildirimler (
  id bigint generated always as identity primary key,
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  alici uuid not null,
  yapan uuid not null,
  tur text not null,
  metin text not null,
  kayit_id text,
  dosya_id text,
  gorev_id text,
  zaman timestamptz not null default now(),
  okundu boolean not null default false
);
create index if not exists bildirimler_alici
  on ofis.bildirimler (ofis_id, alici, id desc);

-- Kim, neyi, ne zaman değiştirdi. Silinen/değişen kaydın eski hâli 90 gün
-- tutulur, sonra boşaltılır.
create table if not exists ofis.gunluk (
  id bigint generated always as identity primary key,
  ofis_id uuid not null references ofis.ofisler on delete cascade,
  kullanici uuid not null,
  islem text not null,
  tur text not null,
  kayit_id text,
  metin text not null default '',
  eski jsonb,
  zaman timestamptz not null default now()
);
create index if not exists gunluk_ofis on ofis.gunluk (ofis_id, id desc);
create index if not exists gunluk_eski on ofis.gunluk (zaman) where eski is not null;

do $$
declare t text;
begin
  for t in select tablename from pg_tables where schemaname = 'ofis' loop
    execute format('alter table ofis.%I enable row level security', t);
  end loop;
end $$;

-- ------------------------------------------------------------ İç işlevler

create or replace function ofis.ben() returns ofis.uyeler
language plpgsql stable security definer set search_path = '' as $$
declare u ofis.uyeler;
begin
  select * into u from ofis.uyeler
   where kullanici = auth.uid() and aktif;
  if not found then raise exception 'UYE_DEGIL: Bu hesap bir ofise bağlı değil.'; end if;
  return u;
end $$;

-- Yazma işlemleri ofis satırını kilitleyip damgayı ilerletir; böylece aynı
-- ofisteki yazmalar sıraya girer ve istemciler değişikliği ucuza anlar.
create or replace function ofis.ben_yazar(p_yonetici boolean) returns ofis.uyeler
language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler;
begin
  u := ofis.ben();
  update ofis.ofisler set damga = nextval('ofis.surum_sirasi') where id = u.ofis_id;
  u := ofis.ben(); -- kilit beklenirken rol/üyelik değişmiş olabilir
  if p_yonetici and u.rol <> 'yonetici' then
    raise exception 'YETKI: Bu işlemi yalnız yönetici yapabilir.';
  end if;
  return u;
end $$;

create or replace function ofis.dosya_erisir(u ofis.uyeler, p_dosya text)
returns boolean language sql stable security definer set search_path = '' as $$
  select u.rol = 'yonetici' or exists (
    select 1 from ofis.atamalar a
     where a.ofis_id = u.ofis_id and a.dosya_id = p_dosya
       and a.kullanici = u.kullanici)
$$;

create or replace function ofis.kisi_erisir(u ofis.uyeler, p_kisi text, p_ekleyen uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select u.rol = 'yonetici'
    or exists (
      select 1 from ofis.dosya_kisileri k
        join ofis.atamalar a on a.ofis_id = k.ofis_id and a.dosya_id = k.dosya_id
       where k.ofis_id = u.ofis_id and k.kisi_id = p_kisi
         and a.kullanici = u.kullanici)
    or (p_ekleyen = u.kullanici and not exists (
      select 1 from ofis.dosya_kisileri k
       where k.ofis_id = u.ofis_id and k.kisi_id = p_kisi))
$$;

-- Erişim kuralının tek yeri.
create or replace function ofis.gorebilir(
  u ofis.uyeler, p_id text, p_tur text, p_dosya text, p_ekleyen uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when u.rol = 'yonetici' then true
    when p_tur in ('ucretler', 'tahsilatlar') then false
    when p_tur = 'gorusmeSablonlari' then true
    when p_tur = 'kisiler' then ofis.kisi_erisir(u, p_id, p_ekleyen)
    when p_dosya is not null then ofis.dosya_erisir(u, p_dosya)
    else p_ekleyen = u.kullanici
  end
$$;

create or replace function ofis.bildir(
  u ofis.uyeler, p_alici uuid, p_tur text, p_metin text,
  p_kayit text, p_dosya text, p_gorev text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_alici = u.kullanici then return; end if;
  insert into ofis.bildirimler
    (ofis_id, alici, yapan, tur, metin, kayit_id, dosya_id, gorev_id)
  values (u.ofis_id, p_alici, u.kullanici, p_tur, left(p_metin, 500),
          p_kayit, p_dosya, p_gorev);
end $$;

create or replace function ofis.yoneticilere_bildir(
  u ofis.uyeler, p_tur text, p_metin text, p_kayit text, p_dosya text, p_gorev text)
returns void language sql security definer set search_path = '' as $$
  select ofis.bildir(u, y.kullanici, p_tur, p_metin, p_kayit, p_dosya, p_gorev)
    from ofis.uyeler y
   where y.ofis_id = u.ofis_id and y.aktif and y.rol = 'yonetici'
$$;

create or replace function ofis.gunluge_yaz(
  u ofis.uyeler, p_islem text, p_tur text, p_kayit text, p_metin text, p_eski jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update ofis.gunluk set eski = null
   where eski is not null and zaman < now() - interval '90 days';
  insert into ofis.gunluk (ofis_id, kullanici, islem, tur, kayit_id, metin, eski)
  values (u.ofis_id, u.kullanici, p_islem, p_tur, p_kayit, left(coalesce(p_metin, ''), 300), p_eski);
end $$;

create or replace function ofis.kayit_basligi(p_tur text, v jsonb) returns text
language sql immutable set search_path = '' as $$
  select coalesce(nullif(trim(case p_tur
    when 'dosyalar' then concat_ws(' ', v->>'mahkeme', v->>'esasNo', v->>'konu')
    when 'kisiler' then v->>'ad'
    when 'belgeler' then v->>'ad'
    when 'isler' then v->>'baslik'
    when 'durusmalar' then left(v->>'tarih', 10)
    when 'notlar' then left(v->>'metin', 80)
    when 'gorusmeler' then v->>'baslik'
    when 'gorusmeSablonlari' then v->>'ad'
    when 'masraflar' then concat_ws(' ', v->>'tur', v->>'aciklama')
    when 'tahsilatlar' then v->>'tur'
    else '' end), ''), p_tur)
$$;

create or replace function ofis.tebligat_mi(p_tur text, v jsonb) returns boolean
language sql immutable set search_path = '' as $$
  select p_tur = 'isler'
     and (v->>'uetsTarihi' is not null or v->>'kaynak' is not null)
$$;

create or replace function ofis.aktif_uye_mi(p_ofis uuid, p_kullanici uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from ofis.uyeler
    where ofis_id = p_ofis and kullanici = p_kullanici and aktif)
$$;

create or replace function ofis.ata(u ofis.uyeler, p_dosya text, p_kullanici uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k ofis.kayitlar;
begin
  select * into k from ofis.kayitlar
   where ofis_id = u.ofis_id and id = p_dosya and tur = 'dosyalar' and not silindi;
  if not found then raise exception 'YOK: Dosya bulunamadı.'; end if;
  if not ofis.aktif_uye_mi(u.ofis_id, p_kullanici) then
    raise exception 'YOK: Kullanıcı bu ofiste etkin değil.';
  end if;
  insert into ofis.atamalar (ofis_id, dosya_id, kullanici, atayan)
  values (u.ofis_id, p_dosya, p_kullanici, u.kullanici)
  on conflict do nothing;
  if found then
    perform ofis.bildir(u, p_kullanici, 'dosya_atandi',
      'Size dosya atandı: ' || ofis.kayit_basligi('dosyalar', k.veri), null, p_dosya, null);
    perform ofis.gunluge_yaz(u, 'atama', 'dosyalar', p_dosya,
      ofis.kayit_basligi('dosyalar', k.veri) || ' → '
      || (select ad from ofis.uyeler where ofis_id = u.ofis_id and kullanici = p_kullanici), null);
  end if;
end $$;

-- Tek kaydı yazar ya da siler.
create or replace function ofis.kayit_yaz(
  u ofis.uyeler, p_id text, p_tur text, p_veri jsonb, p_beklenen bigint, p_sil boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  eski ofis.kayitlar;
  var_mi boolean;
  yeni_dosya text;
  yeni_surum bigint;
  kisiler text[];
  yon boolean := u.rol = 'yonetici';
begin
  select * into eski from ofis.kayitlar where ofis_id = u.ofis_id and id = p_id;
  var_mi := found;

  if var_mi and (eski.tur <> p_tur
      or not ofis.gorebilir(u, eski.id, eski.tur, eski.dosya_id, eski.ekleyen)) then
    raise exception 'YETKI: Bu kayda erişiminiz yok.';
  end if;

  if p_sil then
    if not var_mi or eski.silindi then
      return jsonb_build_object('id', p_id, 'durum', 'silindi');
    end if;
    if not yon and (p_tur in ('dosyalar', 'gorusmeSablonlari')
        or eski.ekleyen <> u.kullanici
        or (p_tur = 'kisiler' and exists (select 1 from ofis.dosya_kisileri
             where ofis_id = u.ofis_id and kisi_id = p_id))) then
      raise exception 'YETKI: Bu kaydı yalnız yönetici silebilir.';
    end if;
    if eski.surum is distinct from p_beklenen then
      return jsonb_build_object('id', p_id, 'durum', 'cakisma', 'surum', eski.surum, 'veri', eski.veri);
    end if;
    perform ofis.gunluge_yaz(u, 'silme', p_tur, p_id, ofis.kayit_basligi(p_tur, eski.veri), eski.veri);
    if not yon and p_tur = 'isler' then
      perform ofis.yoneticilere_bildir(u, 'sure_silindi',
        u.ad || ' bir süre kaydını sildi: ' || ofis.kayit_basligi(p_tur, eski.veri),
        null, eski.dosya_id, null);
    end if;
    update ofis.kayitlar set silindi = true, veri = '{}', guncelleyen = u.kullanici,
      guncelleme = now(), surum = nextval('ofis.surum_sirasi')
     where ofis_id = u.ofis_id and id = p_id;
    if p_tur = 'dosyalar' then
      insert into ofis.gunluk (ofis_id, kullanici, islem, tur, kayit_id, metin, eski)
      select u.ofis_id, u.kullanici, 'silme', k.tur, k.id,
             left(ofis.kayit_basligi(k.tur, k.veri), 300), k.veri
        from ofis.kayitlar k
       where k.ofis_id = u.ofis_id and k.dosya_id = p_id and k.id <> p_id
         and not k.silindi and k.tur <> 'gorusmeler';
      update ofis.kayitlar set silindi = true, veri = '{}', guncelleyen = u.kullanici,
        guncelleme = now(), surum = nextval('ofis.surum_sirasi')
       where ofis_id = u.ofis_id and dosya_id = p_id and not silindi and tur <> 'gorusmeler';
      update ofis.kayitlar set dosya_id = null, veri = veri || '{"dosyaId": null}',
        surum = nextval('ofis.surum_sirasi')
       where ofis_id = u.ofis_id and dosya_id = p_id and tur = 'gorusmeler' and not silindi;
      delete from ofis.atamalar where ofis_id = u.ofis_id and dosya_id = p_id;
      delete from ofis.dosya_kisileri where ofis_id = u.ofis_id and dosya_id = p_id;
      update ofis.gorevler set dosya_id = null, kayit_id = null
       where ofis_id = u.ofis_id and dosya_id = p_id;
    end if;
    return jsonb_build_object('id', p_id, 'durum', 'silindi');
  end if;

  if p_veri is null or jsonb_typeof(p_veri) <> 'object' or p_veri->>'id' is distinct from p_id then
    raise exception 'GECERSIZ: Kayıt biçimi hatalı.';
  end if;
  if var_mi and eski.silindi then
    return jsonb_build_object('id', p_id, 'durum', 'silindi');
  end if;
  if var_mi and eski.surum is distinct from p_beklenen then
    return jsonb_build_object('id', p_id, 'durum', 'cakisma', 'surum', eski.surum, 'veri', eski.veri);
  end if;
  if not yon and p_tur in ('ucretler', 'tahsilatlar') then
    raise exception 'YETKI: Ücret ve tahsilat bilgisini yalnız yönetici yazabilir.';
  end if;

  -- Ücret anlaşması dosya kaydında kullanıcıya gitmesin.
  if p_tur = 'dosyalar' then p_veri := p_veri - 'ucret' - 'taksitler'; end if;

  yeni_dosya := case
    when p_tur = 'dosyalar' then p_id
    when p_tur in ('kisiler', 'gorusmeSablonlari') then null
    else nullif(p_veri->>'dosyaId', '') end;

  if p_tur <> 'dosyalar' and yeni_dosya is not null
     and (not var_mi or yeni_dosya is distinct from eski.dosya_id) then
    if not exists (select 1 from ofis.kayitlar where ofis_id = u.ofis_id
        and id = yeni_dosya and tur = 'dosyalar' and not silindi) then
      raise exception 'YOK: Bağlı dosya bulunamadı.';
    end if;
    if not ofis.dosya_erisir(u, yeni_dosya) then
      raise exception 'YETKI: Bu dosya size atanmamış.';
    end if;
  end if;
  if not yon and var_mi and eski.dosya_id is not null and yeni_dosya is null
     and eski.ekleyen <> u.kullanici then
    raise exception 'YETKI: Kaydı dosyadan yalnız yönetici ya da ekleyen çıkarabilir.';
  end if;
  if var_mi and p_tur = 'belgeler'
     and eski.dosya_adi is distinct from p_veri->>'dosyaAdi' then
    raise exception 'GECERSIZ: Belgenin dosya adı değiştirilemez.';
  end if;

  if p_tur = 'dosyalar' then
    select coalesce(array_agg(distinct x), '{}') into kisiler from (
      select jsonb_array_elements_text(case when jsonb_typeof(p_veri->'muvekkilIds') = 'array'
        then p_veri->'muvekkilIds' else '[]' end) x
      union all
      select jsonb_array_elements_text(case when jsonb_typeof(p_veri->'karsiTarafIds') = 'array'
        then p_veri->'karsiTarafIds' else '[]' end)
      union all
      select p_veri->>'karsiVekilId'
    ) s where x is not null and x <> '';
    -- Kullanıcı, göremediği bir kişiyi dosyasına bağlayıp açamaz.
    if not yon and exists (
      select 1 from unnest(kisiler) as x(kisi)
       where not exists (select 1 from ofis.kayitlar k
         where k.ofis_id = u.ofis_id and k.id = x.kisi and k.tur = 'kisiler'
           and ofis.kisi_erisir(u, k.id, k.ekleyen))) then
      raise exception 'YETKI: Dosyadaki bir kişiye erişiminiz yok.';
    end if;
  end if;

  if var_mi then
    if eski.veri = p_veri then
      return jsonb_build_object('id', p_id, 'durum', 'tamam', 'surum', eski.surum);
    end if;
    update ofis.kayitlar set veri = p_veri, dosya_id = yeni_dosya,
      guncelleyen = u.kullanici, guncelleme = now(), surum = nextval('ofis.surum_sirasi')
     where ofis_id = u.ofis_id and id = p_id returning surum into yeni_surum;
    perform ofis.gunluge_yaz(u, 'değişiklik', p_tur, p_id, ofis.kayit_basligi(p_tur, p_veri), eski.veri);
    if not yon and p_tur = 'isler' and eski.veri->>'sonGun' is distinct from p_veri->>'sonGun' then
      perform ofis.yoneticilere_bildir(u, 'son_gun_degisti',
        u.ad || ' son günü değiştirdi: ' || ofis.kayit_basligi(p_tur, p_veri)
        || ' (' || coalesce(left(eski.veri->>'sonGun', 10), '-') || ' → '
        || coalesce(left(p_veri->>'sonGun', 10), '-') || ')', p_id, yeni_dosya, null);
    end if;
  else
    insert into ofis.kayitlar (ofis_id, id, tur, dosya_id, veri, dosya_adi, ekleyen, guncelleyen)
    values (u.ofis_id, p_id, p_tur, yeni_dosya, p_veri,
      case when p_tur = 'belgeler' then p_veri->>'dosyaAdi' end, u.kullanici, u.kullanici)
    returning surum into yeni_surum;
    perform ofis.gunluge_yaz(u, 'ekleme', p_tur, p_id, ofis.kayit_basligi(p_tur, p_veri), null);
    if p_tur = 'dosyalar' and not yon then
      insert into ofis.atamalar (ofis_id, dosya_id, kullanici, atayan)
      values (u.ofis_id, p_id, u.kullanici, u.kullanici) on conflict do nothing;
      perform ofis.yoneticilere_bildir(u, 'dosya_eklendi',
        u.ad || ' yeni dosya ekledi: ' || ofis.kayit_basligi(p_tur, p_veri), null, p_id, null);
    end if;
    if ofis.tebligat_mi(p_tur, p_veri) then
      perform ofis.yoneticilere_bildir(u, 'tebligat',
        u.ad || ' tebligat çekti: ' || ofis.kayit_basligi(p_tur, p_veri), p_id, yeni_dosya, null);
    end if;
  end if;

  if p_tur = 'dosyalar' then
    delete from ofis.dosya_kisileri
     where ofis_id = u.ofis_id and dosya_id = p_id and kisi_id <> all (kisiler);
    insert into ofis.dosya_kisileri (ofis_id, dosya_id, kisi_id)
    select u.ofis_id, p_id, x from unnest(kisiler) x on conflict do nothing;
  end if;
  return jsonb_build_object('id', p_id, 'durum', 'tamam', 'surum', yeni_surum);
end $$;

-- ------------------------------------------------- İstemciye açık işlevler

create or replace function public.ofis_kur(p_ad text, p_benim_adim text, p_kurulum_kodu text)
returns void language plpgsql security definer set search_path = '' as $$
declare o uuid;
begin
  if auth.uid() is null then raise exception 'OTURUM: Giriş yapın.'; end if;
  if exists (select 1 from ofis.uyeler where kullanici = auth.uid() and aktif) then
    raise exception 'GECERSIZ: Bu hesap zaten bir ofise bağlı.';
  end if;
  update ofis.kurulum_kodlari set kullanan = auth.uid(), kullanma = now()
   where kod = upper(trim(p_kurulum_kodu)) and kullanan is null;
  if not found then raise exception 'GECERSIZ: Kurulum kodu hatalı ya da kullanılmış.'; end if;
  insert into ofis.ofisler (ad, kuran) values (trim(p_ad), auth.uid()) returning id into o;
  insert into ofis.uyeler (ofis_id, kullanici, ad, eposta, rol)
  values (o, auth.uid(), trim(p_benim_adim),
    coalesce((select email from auth.users where id = auth.uid()), ''), 'yonetici');
end $$;

create or replace function public.davet_olustur(p_rol text) returns text
language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(true); kod text;
begin
  -- v4 uuid'nin ilk 12 onaltılık basamağı tamamen rastgeledir (48 bit).
  kod := upper(left(replace(gen_random_uuid()::text, '-', ''), 12));
  insert into ofis.davetler (ofis_id, kod_ozeti, rol, davet_eden)
  values (u.ofis_id, sha256(convert_to(kod, 'UTF8')), p_rol, u.kullanici);
  return substr(kod, 1, 4) || '-' || substr(kod, 5, 4) || '-' || substr(kod, 9, 4);
end $$;

create or replace function public.ofise_katil(p_kod text, p_benim_adim text)
returns void language plpgsql security definer set search_path = '' as $$
declare d ofis.davetler; u ofis.uyeler;
begin
  if auth.uid() is null then raise exception 'OTURUM: Giriş yapın.'; end if;
  if exists (select 1 from ofis.uyeler where kullanici = auth.uid() and aktif) then
    raise exception 'GECERSIZ: Bu hesap zaten bir ofise bağlı.';
  end if;
  update ofis.davetler set kullanan = auth.uid()
   where kod_ozeti = sha256(convert_to(upper(regexp_replace(p_kod, '[^0-9A-Fa-f]', '', 'g')), 'UTF8'))
     and kullanan is null and son_kullanma > now()
  returning * into d;
  if not found then raise exception 'GECERSIZ: Davet kodu hatalı, kullanılmış ya da süresi dolmuş.'; end if;
  insert into ofis.uyeler (ofis_id, kullanici, ad, eposta, rol)
  values (d.ofis_id, auth.uid(), trim(p_benim_adim),
    coalesce((select email from auth.users where id = auth.uid()), ''), d.rol)
  on conflict (ofis_id, kullanici) do update
    set aktif = true, rol = excluded.rol, ad = excluded.ad;
  u := ofis.ben_yazar(false);
  perform ofis.yoneticilere_bildir(u, 'uye_katildi', u.ad || ' ofise katıldı.', null, null, null);
  perform ofis.gunluge_yaz(u, 'katılma', 'uyeler', null, u.ad, null);
end $$;

-- Eşitlemenin okuma ayağı. Damga değişmediyse tek satır döner.
create or replace function public.ofis_durum(p_damga bigint default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben(); o ofis.ofisler; yon boolean;
begin
  select * into o from ofis.ofisler where id = u.ofis_id;
  if p_damga = o.damga then return jsonb_build_object('damga', o.damga, 'ayni', true); end if;
  yon := u.rol = 'yonetici';
  return jsonb_build_object(
    'damga', o.damga,
    'ofis', jsonb_build_object('id', o.id, 'ad', o.ad),
    'ben', jsonb_build_object('id', u.kullanici, 'ad', u.ad, 'rol', u.rol),
    'uyeler', (select coalesce(jsonb_agg(jsonb_build_object('id', y.kullanici, 'ad', y.ad,
        'rol', y.rol, 'aktif', y.aktif,
        'eposta', case when yon then y.eposta else '' end) order by y.ad), '[]')
      from ofis.uyeler y where y.ofis_id = u.ofis_id),
    'atamalar', (select coalesce(jsonb_agg(jsonb_build_array(a.dosya_id, a.kullanici)), '[]')
      from ofis.atamalar a
     where a.ofis_id = u.ofis_id and ofis.dosya_erisir(u, a.dosya_id)),
    'gorevler', (select coalesce(jsonb_agg(to_jsonb(g) - 'ofis_id' order by g.olusturma desc), '[]')
      from ofis.gorevler g
     where g.ofis_id = u.ofis_id and (yon or g.atanan = u.kullanici)),
    'kararlar', (select coalesce(jsonb_agg(to_jsonb(t) - 'ofis_id'), '[]')
      from ofis.tebligat_kararlari t where t.ofis_id = u.ofis_id and yon),
    'bildirimler', (select coalesce(jsonb_agg(to_jsonb(b) - 'ofis_id' - 'alici' order by b.id desc), '[]')
      from (select * from ofis.bildirimler
        where ofis_id = u.ofis_id and alici = u.kullanici order by id desc limit 100) b),
    'gunluk', (select coalesce(jsonb_agg(to_jsonb(l) - 'ofis_id' - 'eski' order by l.id desc), '[]')
      from (select * from ofis.gunluk where ofis_id = u.ofis_id and yon
        order by id desc limit 200) l),
    'kayitlar', (select coalesce(jsonb_object_agg(k.id, k.surum), '{}')
      from ofis.kayitlar k where k.ofis_id = u.ofis_id and not k.silindi
       and ofis.gorebilir(u, k.id, k.tur, k.dosya_id, k.ekleyen))
  );
end $$;

create or replace function public.kayitlari_getir(p_idler text[])
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben();
begin
  return (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'tur', k.tur,
      'surum', k.surum, 'ekleyen', k.ekleyen, 'veri', k.veri)), '[]')
    from ofis.kayitlar k
   where k.ofis_id = u.ofis_id and k.id = any (p_idler) and not k.silindi
     and ofis.gorebilir(u, k.id, k.tur, k.dosya_id, k.ekleyen));
end $$;

-- [{id, tur, veri, beklenen, sil}] listesini sırayla yazar. Bir kaydın
-- reddedilmesi diğerlerini etkilemez.
create or replace function public.kayitlari_yaz(p_liste jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(false); e jsonb; sonuc jsonb := '[]';
begin
  if jsonb_array_length(p_liste) > 500 then raise exception 'GECERSIZ: Liste çok uzun.'; end if;
  for e in select * from jsonb_array_elements(p_liste) loop
    begin
      sonuc := sonuc || jsonb_build_array(ofis.kayit_yaz(u, e->>'id', e->>'tur', e->'veri',
        (e->>'beklenen')::bigint, coalesce((e->>'sil')::boolean, false)));
    exception
      when raise_exception then
        sonuc := sonuc || jsonb_build_array(jsonb_build_object(
          'id', e->>'id', 'durum', 'hata', 'mesaj', sqlerrm));
      when check_violation or unique_violation or not_null_violation
          or invalid_text_representation then
        sonuc := sonuc || jsonb_build_array(jsonb_build_object(
          'id', e->>'id', 'durum', 'hata', 'mesaj', 'GECERSIZ: Kayıt kabul edilmedi.'));
    end;
  end loop;
  return sonuc;
end $$;

create or replace function public.dosya_ata(p_dosya text, p_kullanici uuid, p_ekle boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(true);
begin
  if p_ekle then perform ofis.ata(u, p_dosya, p_kullanici); return; end if;
  delete from ofis.atamalar
   where ofis_id = u.ofis_id and dosya_id = p_dosya and kullanici = p_kullanici;
  if found then
    perform ofis.gunluge_yaz(u, 'atama kaldırma', 'dosyalar', p_dosya,
      (select ad from ofis.uyeler where ofis_id = u.ofis_id and kullanici = p_kullanici), null);
  end if;
end $$;

create or replace function public.gorev_yaz(
  p_id text, p_baslik text, p_aciklama text, p_dosya text, p_kayit text,
  p_atanan uuid, p_son_gun date)
returns void language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(true); eski ofis.gorevler;
begin
  if not ofis.aktif_uye_mi(u.ofis_id, p_atanan) then
    raise exception 'YOK: Kullanıcı bu ofiste etkin değil.';
  end if;
  if p_kayit is not null and not exists (select 1 from ofis.kayitlar
      where ofis_id = u.ofis_id and id = p_kayit and tur = 'isler' and not silindi
        and dosya_id is not distinct from p_dosya) then
    raise exception 'YOK: Bağlı tebligat bu dosyada bulunamadı.';
  end if;
  if p_dosya is not null then perform ofis.ata(u, p_dosya, p_atanan); end if;
  select * into eski from ofis.gorevler where ofis_id = u.ofis_id and id = p_id;
  insert into ofis.gorevler
    (ofis_id, id, baslik, aciklama, dosya_id, kayit_id, atanan, atayan, son_gun)
  values (u.ofis_id, p_id, trim(p_baslik), coalesce(p_aciklama, ''), p_dosya, p_kayit,
    p_atanan, u.kullanici, p_son_gun)
  on conflict (ofis_id, id) do update set baslik = excluded.baslik,
    aciklama = excluded.aciklama, dosya_id = excluded.dosya_id, kayit_id = excluded.kayit_id,
    atanan = excluded.atanan, son_gun = excluded.son_gun, guncelleme = now();
  if eski.id is null or eski.atanan <> p_atanan then
    perform ofis.bildir(u, p_atanan, 'gorev', 'Yeni iş: ' || trim(p_baslik), p_kayit, p_dosya, p_id);
  else
    perform ofis.bildir(u, p_atanan, 'gorev', 'İş güncellendi: ' || trim(p_baslik), p_kayit, p_dosya, p_id);
  end if;
  perform ofis.gunluge_yaz(u, 'iş atama', 'gorevler', p_id, trim(p_baslik) || ' → '
    || (select ad from ofis.uyeler where ofis_id = u.ofis_id and kullanici = p_atanan), null);
end $$;

create or replace function public.gorev_durum(p_id text, p_durum text, p_yanit text)
returns void language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(false); g ofis.gorevler; yazi text;
begin
  select * into g from ofis.gorevler where ofis_id = u.ofis_id and id = p_id
    and (u.rol = 'yonetici' or atanan = u.kullanici);
  if not found then raise exception 'YOK: İş bulunamadı.'; end if;
  if u.rol <> 'yonetici' and (p_durum not in ('yapiliyor', 'kontrolde') or g.durum = 'tamamlandi') then
    raise exception 'YETKI: İşi yalnız yönetici onaylayabilir ya da iade edebilir.';
  end if;
  update ofis.gorevler set durum = p_durum, yanit = coalesce(p_yanit, yanit), guncelleme = now()
   where ofis_id = u.ofis_id and id = p_id;
  yazi := case p_durum when 'yapiliyor' then 'başladı' when 'kontrolde' then 'kontrole gönderdi'
    when 'iade' then 'iade etti' when 'tamamlandi' then 'onayladı' else 'yeniden açtı' end;
  if u.rol = 'yonetici' then
    perform ofis.bildir(u, g.atanan, 'gorev', u.ad || ' işi ' || yazi || ': ' || g.baslik,
      g.kayit_id, g.dosya_id, p_id);
  else
    perform ofis.yoneticilere_bildir(u, 'gorev',
      u.ad || case when p_durum = 'yapiliyor' then ' işe ' else ' işi ' end || yazi || ': ' || g.baslik,
      g.kayit_id, g.dosya_id, p_id);
  end if;
  perform ofis.gunluge_yaz(u, 'iş durumu', 'gorevler', p_id, g.baslik || ': ' || yazi, null);
end $$;

create or replace function public.gorev_sil(p_id text)
returns void language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(true); b text;
begin
  delete from ofis.gorevler where ofis_id = u.ofis_id and id = p_id returning baslik into b;
  if b is not null then perform ofis.gunluge_yaz(u, 'silme', 'gorevler', p_id, b, null); end if;
end $$;

-- Tebligat kararı: p_kullanici boşsa dosyaya bakan devam eder; doluysa
-- dosya o kullanıcıya da açılır (önceki bakan erişimini korur).
create or replace function public.tebligat_karari(p_kayit text, p_kullanici uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(true); k ofis.kayitlar; a uuid;
begin
  select * into k from ofis.kayitlar where ofis_id = u.ofis_id and id = p_kayit
    and tur = 'isler' and not silindi;
  if not found then raise exception 'YOK: Tebligat bulunamadı.'; end if;
  if p_kullanici is not null then
    if k.dosya_id is null then raise exception 'GECERSIZ: Önce tebligatı bir dosyaya bağlayın.'; end if;
    perform ofis.ata(u, k.dosya_id, p_kullanici);
    perform ofis.bildir(u, p_kullanici, 'tebligat', 'Size tebligat atandı: '
      || ofis.kayit_basligi('isler', k.veri), p_kayit, k.dosya_id, null);
  else
    for a in select kullanici from ofis.atamalar
      where ofis_id = u.ofis_id and dosya_id = k.dosya_id loop
      perform ofis.bildir(u, a, 'tebligat', 'Tebligatla siz ilgileniyorsunuz: '
        || ofis.kayit_basligi('isler', k.veri), p_kayit, k.dosya_id, null);
    end loop;
  end if;
  insert into ofis.tebligat_kararlari (ofis_id, kayit_id, karar, atanan, yapan)
  values (u.ofis_id, p_kayit, case when p_kullanici is null then 'devam' else 'atandi' end,
    p_kullanici, u.kullanici)
  on conflict (ofis_id, kayit_id) do update set karar = excluded.karar,
    atanan = excluded.atanan, yapan = excluded.yapan, zaman = now();
  perform ofis.gunluge_yaz(u, 'tebligat kararı', 'isler', p_kayit,
    ofis.kayit_basligi('isler', k.veri), null);
end $$;

create or replace function public.uye_guncelle(p_kullanici uuid, p_rol text, p_aktif boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(true); y ofis.uyeler;
begin
  update ofis.uyeler set rol = p_rol, aktif = p_aktif
   where ofis_id = u.ofis_id and kullanici = p_kullanici returning * into y;
  if not found then raise exception 'YOK: Kullanıcı bulunamadı.'; end if;
  if not exists (select 1 from ofis.uyeler
      where ofis_id = u.ofis_id and aktif and rol = 'yonetici') then
    raise exception 'GECERSIZ: Ofiste en az bir yönetici kalmalı.';
  end if;
  perform ofis.gunluge_yaz(u, 'kullanıcı', 'uyeler', null,
    y.ad || ': ' || case when not p_aktif then 'erişimi kapatıldı'
      when p_rol = 'yonetici' then 'yönetici yapıldı' else 'kullanıcı yapıldı' end, null);
end $$;

-- Ayrılan kişinin dosyalarını ve bitmemiş işlerini başkasına geçirir.
create or replace function public.isleri_devret(p_eski uuid, p_yeni uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(true); n integer;
begin
  if p_eski = p_yeni then raise exception 'GECERSIZ: Farklı bir kullanıcı seçin.'; end if;
  if not ofis.aktif_uye_mi(u.ofis_id, p_yeni) then
    raise exception 'YOK: Kullanıcı bu ofiste etkin değil.';
  end if;
  insert into ofis.atamalar (ofis_id, dosya_id, kullanici, atayan)
  select ofis_id, dosya_id, p_yeni, u.kullanici from ofis.atamalar
   where ofis_id = u.ofis_id and kullanici = p_eski on conflict do nothing;
  delete from ofis.atamalar where ofis_id = u.ofis_id and kullanici = p_eski;
  get diagnostics n = row_count;
  update ofis.gorevler set atanan = p_yeni, guncelleme = now()
   where ofis_id = u.ofis_id and atanan = p_eski and durum <> 'tamamlandi';
  perform ofis.bildir(u, p_yeni, 'dosya_atandi', n || ' dosya size devredildi.', null, null, null);
  perform ofis.gunluge_yaz(u, 'devir', 'uyeler', null, n || ' dosya devredildi', null);
  return n;
end $$;

create or replace function public.bildirimler_okundu(p_idler bigint[])
returns void language plpgsql security definer set search_path = '' as $$
declare u ofis.uyeler := ofis.ben_yazar(false);
begin
  update ofis.bildirimler set okundu = true
   where ofis_id = u.ofis_id and alici = u.kullanici and id = any (p_idler);
end $$;

-- ---------------------------------------------------------- Belge deposu
-- Nesne adı: <ofis_id>/<dosyaAdi>

create or replace function ofis.belge_izni(p_ad text, p_islem text) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare u ofis.uyeler; k ofis.kayitlar;
begin
  select * into u from ofis.uyeler where kullanici = auth.uid() and aktif;
  if not found or split_part(p_ad, '/', 1) <> u.ofis_id::text then return false; end if;
  select * into k from ofis.kayitlar where ofis_id = u.ofis_id and tur = 'belgeler'
    and dosya_adi = substr(p_ad, length(u.ofis_id::text) + 2);
  if not found then return false; end if;
  if k.silindi then
    return p_islem in ('oku', 'sil') and (u.rol = 'yonetici' or k.guncelleyen = u.kullanici);
  end if;
  return p_islem in ('oku', 'yaz')
    and ofis.gorebilir(u, k.id, k.tur, k.dosya_id, k.ekleyen);
end $$;

insert into storage.buckets (id, name, public, file_size_limit)
values ('belgeler', 'belgeler', false, 52428800) on conflict (id) do update set public = false;

drop policy if exists "ofis belge oku" on storage.objects;
drop policy if exists "ofis belge yaz" on storage.objects;
drop policy if exists "ofis belge sil" on storage.objects;
create policy "ofis belge oku" on storage.objects for select to authenticated
  using (bucket_id = 'belgeler' and ofis.belge_izni(name, 'oku'));
create policy "ofis belge yaz" on storage.objects for insert to authenticated
  with check (bucket_id = 'belgeler' and ofis.belge_izni(name, 'yaz'));
create policy "ofis belge sil" on storage.objects for delete to authenticated
  using (bucket_id = 'belgeler' and ofis.belge_izni(name, 'sil'));

-- -------------------------------------------------------------- Yetkiler

revoke all on schema ofis from public, anon, authenticated;
revoke all on all tables in schema ofis from public, anon, authenticated;
revoke all on all sequences in schema ofis from public, anon, authenticated;
revoke all on all functions in schema ofis from public, anon, authenticated;
grant usage on schema ofis to authenticated; -- yalnız depo politikaları için
grant execute on function ofis.belge_izni(text, text) to authenticated;

do $$
declare f text;
begin
  foreach f in array array[
    'ofis_kur(text, text, text)', 'davet_olustur(text)', 'ofise_katil(text, text)',
    'ofis_durum(bigint)', 'kayitlari_getir(text[])', 'kayitlari_yaz(jsonb)',
    'dosya_ata(text, uuid, boolean)',
    'gorev_yaz(text, text, text, text, text, uuid, date)',
    'gorev_durum(text, text, text)', 'gorev_sil(text)',
    'tebligat_karari(text, uuid)', 'uye_guncelle(uuid, text, boolean)',
    'isleri_devret(uuid, uuid)', 'bildirimler_okundu(bigint[])'
  ] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;
