-- Erişim kurallarının testi: psql -v ON_ERROR_STOP=1 ile çalışır.
\set ON_ERROR_STOP 1
\set QUIET 1
insert into auth.users (id, email) values
 ('00000000-0000-0000-0000-00000000000a','patron@x'), ('00000000-0000-0000-0000-00000000000b','b@x'),
 ('00000000-0000-0000-0000-00000000000c','c@x'), ('00000000-0000-0000-0000-00000000000d','yabanci@x');
insert into ofis.kurulum_kodlari values ('KOD1'), ('KOD2');

create schema t;
create function t.kim(k text) returns void language sql as
 $$ select set_config('request.jwt.claim.sub', case when k='' then '' else '00000000-0000-0000-0000-00000000000'||k end, false) $$;
create function t.esit(ne text, a anyelement, b anyelement) returns void language plpgsql as
 $$ begin if a is distinct from b then raise exception 'BAŞARISIZ % : % <> %', ne, a, b; end if; raise notice 'tamam: %', ne; end $$;
create function t.red(ne text, s text, parca text) returns void language plpgsql as $$
 begin
   begin execute s; exception when others then
     if sqlerrm not like '%'||parca||'%' then raise exception 'BAŞARISIZ % : beklenmeyen hata %', ne, sqlerrm; end if;
     raise notice 'tamam: %', ne; return; end;
   raise exception 'BAŞARISIZ % : izin verildi', ne;
 end $$;
create function t.yaz(tur text, v jsonb, b bigint default null, sil boolean default false) returns jsonb language sql as
 $$ select public.kayitlari_yaz(jsonb_build_array(jsonb_build_object('id',v->>'id','tur',tur,'veri',v,'beklenen',b,'sil',sil)))->0 $$;
create function t.gorur(k text) returns boolean language sql as
 $$ select public.ofis_durum()->'kayitlar' ? k and jsonb_array_length(public.kayitlari_getir(array[k]))=1 $$;
create function t.surum(k text) returns bigint language sql as $$ select (public.ofis_durum()->'kayitlar'->>k)::bigint $$;
grant usage on schema t to authenticated, anon; grant execute on all functions in schema t to authenticated, anon;
create temp table kod(k text); grant all on kod to authenticated;
set role authenticated;

select t.kim('a');
select t.red('üye olmayan okuyamaz', 'select public.ofis_durum()', 'UYE_DEGIL');
select t.red('hatalı kurulum kodu', $$select public.ofis_kur('X','P','YOK')$$, 'Kurulum kodu');
select public.ofis_kur('Ofis 1','Patron','kod1');
select t.red('tabloya doğrudan erişim yok', 'select * from ofis.kayitlar', 'permission denied');
select t.red('iç işlev çağrılamaz', 'select ofis.ben()', 'permission denied');
insert into kod select public.davet_olustur('kullanici');
select t.kim('b'); select public.ofise_katil((select k from kod),'Bora');
select t.kim('c'); select t.red('davet kodu tek kullanımlık', $$select public.ofise_katil((select k from kod),'Can')$$, 'Davet kodu');
select t.kim('a'); update kod set k = public.davet_olustur('kullanici');
select t.kim('c'); select public.ofise_katil(lower((select k from kod)),'Can');
select t.kim('d'); select public.ofis_kur('Ofis 2','Yabancı','KOD2');

-- Yönetici dosya açar
select t.kim('a');
select t.yaz('kisiler','{"id":"k1","ad":"Ayşe"}');
select t.yaz('dosyalar','{"id":"d1","esasNo":"2026/1","muvekkilIds":["k1"],"ucret":5000,"taksitler":[]}');
select t.yaz('ucretler','{"id":"d1#ucret","dosyaId":"d1","ucret":5000}');
select t.yaz('tahsilatlar','{"id":"th1","dosyaId":"d1","tutar":10}');
select t.yaz('notlar','{"id":"n1","dosyaId":"d1","metin":"gizli"}');
select t.esit('ücret dosya kaydından ayıklanır', (public.kayitlari_getir('{d1}')->0->'veri') ? 'ucret', false);

select t.kim('b');
select t.esit('atanmayan dosya görünmez', t.gorur('d1') or t.gorur('n1') or t.gorur('k1'), false);
select t.esit('atanmayan dosyaya yazılamaz', t.yaz('notlar','{"id":"n2","dosyaId":"d1","metin":"x"}')->>'mesaj', 'YETKI: Bu dosya size atanmamış.');
select t.esit('görünmeyen kayıt ezilemez', t.yaz('notlar','{"id":"n1","dosyaId":null,"metin":"x"}')->>'durum', 'hata');
select t.esit('görünmeyen kişi bağlanıp açılamaz', t.yaz('dosyalar','{"id":"dx","muvekkilIds":["k1"]}')->>'mesaj', 'YETKI: Dosyadaki bir kişiye erişiminiz yok.');
select t.red('kullanıcı atama yapamaz', $$select public.dosya_ata('d1',auth.uid(),true)$$, 'YETKI');
select t.red('kullanıcı rol veremez', $$select public.uye_guncelle(auth.uid(),'yonetici',true)$$, 'YETKI');
select t.red('kullanıcı davet edemez', $$select public.davet_olustur('yonetici')$$, 'YETKI');
select t.red('kullanıcı iş atayamaz', $$select public.gorev_yaz('g0','x','','d1',null,auth.uid(),null)$$, 'YETKI');
select t.red('kullanıcı tebligat kararı veremez', $$select public.tebligat_karari('n1',null)$$, 'YETKI');

-- Kullanıcı kendi dosyasını ve tebligatını ekler
select t.yaz('kisiler','{"id":"k2","ad":"Mehmet"}');
select t.esit('kullanıcı dosya ekler', t.yaz('dosyalar','{"id":"d2","esasNo":"2026/2","muvekkilIds":["k2"]}')->>'durum','tamam');
select t.esit('eklediği dosyayı görür', t.gorur('d2') and t.gorur('k2'), true);
select t.yaz('isler','{"id":"i1","dosyaId":"d2","baslik":"Tebligat","uetsTarihi":"2026-12-20","sonGun":"2027-01-08"}');
select t.yaz('isler','{"id":"i2","baslik":"Dosyasız tebligat","kaynak":"sms","sonGun":"2027-01-08"}');
select t.esit('kullanıcı ücret yazamaz', t.yaz('ucretler','{"id":"d2#ucret","dosyaId":"d2","ucret":1}')->>'durum','hata');
select t.yaz('belgeler','{"id":"b1","dosyaId":"d2","ad":"Dilekçe","dosyaAdi":"b1.pdf"}');
insert into storage.objects(bucket_id,name) values ('belgeler', (public.ofis_durum()->'ofis'->>'id')||'/b1.pdf');
select t.red('kaydı olmayan belge yüklenemez', $$insert into storage.objects(bucket_id,name) values ('belgeler', (public.ofis_durum()->'ofis'->>'id')||'/yok.pdf')$$, 'row-level security');

select t.kim('c');
select t.esit('diğer kullanıcı hiçbirini görmez', t.gorur('d2') or t.gorur('i1') or t.gorur('i2') or t.gorur('b1') or t.gorur('k2'), false);
select t.esit('diğer kullanıcı belgeyi indiremez', (select count(*) from storage.objects), 0::bigint);
select t.esit('belge adı çalınamaz', t.yaz('belgeler','{"id":"b9","dosyaId":"","dosyaAdi":"b1.pdf"}')->>'durum','hata');
select t.esit('aynı ofiste e-posta sızmaz', (select count(*) from jsonb_array_elements(public.ofis_durum()->'uyeler') x where x->>'eposta'<>''), 0::bigint);
select t.esit('günlük kullanıcıya kapalı', jsonb_array_length(public.ofis_durum()->'gunluk'), 0);
select t.kim('d');
select t.esit('başka ofis görmez', t.gorur('d1') or t.gorur('i1'), false);
select t.esit('başka ofis belgeyi görmez', (select count(*) from storage.objects), 0::bigint);

-- Patrona düşer
select t.kim('a');
select t.esit('yönetici hepsini görür', t.gorur('d2') and t.gorur('i1') and t.gorur('i2') and t.gorur('b1'), true);
select t.esit('tebligat bildirimi patrona düşer', (select count(*) from jsonb_array_elements(public.ofis_durum()->'bildirimler') x where x->>'tur'='tebligat'), 2::bigint);
select t.red('dosyasız tebligat atanamaz', $$select public.tebligat_karari('i2','00000000-0000-0000-0000-00000000000c')$$, 'Önce tebligatı');
select public.tebligat_karari('i1','00000000-0000-0000-0000-00000000000c');
select public.gorev_yaz('g1','Cevap dilekçesi yaz','','d2','i1','00000000-0000-0000-0000-00000000000c',null);
select t.kim('c'); select t.esit('yeni kullanıcı dosyayı görür', t.gorur('d2') and t.gorur('i1') and t.gorur('b1') and t.gorur('k2'), true);
select t.esit('işi görür', jsonb_array_length(public.ofis_durum()->'gorevler'), 1);
select t.esit('belgeyi indirir', (select count(*) from storage.objects), 1::bigint);
select t.red('kullanıcı işi onaylayamaz', $$select public.gorev_durum('g1','tamamlandi',null)$$, 'YETKI');
select public.gorev_durum('g1','kontrolde','Taslak hazır');
select t.esit('atanan kişi dosya silemez', t.yaz('dosyalar','{"id":"d2"}',t.surum('d2'),true)->>'durum','hata');
select t.esit('başkasının kaydını silemez', t.yaz('isler','{"id":"i1"}',t.surum('i1'),true)->>'durum','hata');
select t.esit('eski sürümle yazma çakışır', t.yaz('isler','{"id":"i1","dosyaId":"d2","baslik":"y","sonGun":"2027-01-09"}',1)->>'durum','cakisma');
select t.esit('son günü değiştirir', t.yaz('isler','{"id":"i1","dosyaId":"d2","baslik":"Tebligat","uetsTarihi":"2026-12-20","sonGun":"2027-01-09"}',t.surum('i1'))->>'durum','tamam');
select t.kim('b'); select t.esit('önceki kullanıcı da görür', t.gorur('d2') and t.gorur('i1'), true);
select t.esit('başkasının işini görmez', jsonb_array_length(public.ofis_durum()->'gorevler'), 0);
select t.red('başkasının işini değiştiremez', $$select public.gorev_durum('g1','yapiliyor',null)$$, 'YOK');

-- Erişim geri alınır
select t.kim('a');
select t.esit('son gün değişikliği bildirilir', (select count(*) from jsonb_array_elements(public.ofis_durum()->'bildirimler') x where x->>'tur'='son_gun_degisti'), 1::bigint);
select public.dosya_ata('d2','00000000-0000-0000-0000-00000000000b',false);
select t.kim('b'); select t.esit('atama kalkınca ekleyen de göremez', t.gorur('d2') or t.gorur('i1') or t.gorur('b1') or t.gorur('k2'), false);
select t.esit('damga aynıysa kısa cevap', public.ofis_durum((public.ofis_durum()->>'damga')::bigint)->>'ayni','true');
select t.kim('a'); select t.red('son yönetici düşürülemez', $$select public.uye_guncelle(auth.uid(),'kullanici',true)$$, 'en az bir yönetici');
select t.esit('devir', public.isleri_devret('00000000-0000-0000-0000-00000000000c','00000000-0000-0000-0000-00000000000b'), 1);
select public.uye_guncelle('00000000-0000-0000-0000-00000000000c','kullanici',false);
select t.kim('c'); select t.red('kapatılan üye okuyamaz','select public.ofis_durum()','UYE_DEGIL');
select t.esit('kapatılan üye belge göremez', (select count(*) from storage.objects), 0::bigint);
select t.kim('b'); select t.esit('devralan görür', t.gorur('d2') and jsonb_array_length(public.ofis_durum()->'gorevler')=1, true);
-- Dosya silme
select t.kim('a'); select t.esit('yönetici siler', t.yaz('dosyalar','{"id":"d2"}',t.surum('d2'),true)->>'durum','silindi');
select t.esit('bağlı kayıtlar da silinir', t.gorur('i1') or t.gorur('b1'), false);
select t.esit('silinen geri gelmez', t.yaz('isler','{"id":"i1","dosyaId":"d2","baslik":"y","sonGun":"2027-01-09"}',1)->>'durum','silindi');
select t.kim(''); select t.red('oturumsuz', 'select public.ofis_durum()','UYE_DEGIL');
reset role; set role anon; select t.red('anon çağıramaz','select public.ofis_durum()','permission denied');
