import 'dart:typed_data';

import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import 'alan.dart';

/// Google Drive üzerinde ofis alanı. Yalnız `drive.file` izni kullanılır:
/// uygulama kendi oluşturduğu ya da kullanıcının seçtiği dosyalara erişir,
/// Drive'daki diğer dosyaları göremez.
class DriveAlani implements OfisAlani {
  final drive.DriveApi _api;
  DriveAlani(http.Client istemci) : _api = drive.DriveApi(istemci);

  static const _isaret = 'avukatAjandaOfis';

  Future<T> _dene<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on drive.DetailedApiRequestError catch (e) {
      if (e.status == 404) throw ErisimYok();
      rethrow;
    }
  }

  @override
  Future<String> dosyaOlustur(
    String ad,
    Uint8List veri, {
    String? klasor,
    bool ana = false,
  }) => _dene(() async {
    final f = await _api.files.create(
      drive.File(
        name: ad,
        parents: klasor == null ? null : [klasor],
        appProperties: ana ? {_isaret: 'ana'} : null,
      ),
      uploadMedia: drive.Media(Stream.value(veri), veri.length),
      $fields: 'id',
    );
    return f.id!;
  });

  @override
  Future<String> klasorOlustur(String ad, {String? ust}) => _dene(() async {
    final f = await _api.files.create(
      drive.File(
        name: ad,
        mimeType: 'application/vnd.google-apps.folder',
        parents: ust == null ? null : [ust],
      ),
      $fields: 'id',
    );
    return f.id!;
  });

  @override
  Future<Uint8List> oku(String id) => _dene(() async {
    final m = await _api.files.get(
      id,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;
    final b = BytesBuilder(copy: false);
    await for (final p in m.stream) {
      b.add(p);
    }
    return b.takeBytes();
  });

  @override
  Future<void> yaz(String id, Uint8List veri) => _dene(
    () => _api.files.update(
      drive.File(),
      id,
      uploadMedia: drive.Media(Stream.value(veri), veri.length),
      $fields: 'id',
    ),
  );

  @override
  Future<String> damga(String id) => _dene(() async {
    final f = await _api.files.get(
      id,
      $fields: 'headRevisionId, md5Checksum, trashed',
    ) as drive.File;
    if (f.trashed ?? false) throw ErisimYok();
    return f.headRevisionId ?? f.md5Checksum ?? '';
  });

  @override
  Future<void> paylas(String id, String eposta, {bool yazabilir = false}) =>
      _dene(
        () => _api.permissions.create(
          drive.Permission(
            type: 'user',
            role: yazabilir ? 'writer' : 'reader',
            emailAddress: eposta,
          ),
          id,
          sendNotificationEmail: false,
          $fields: 'id',
        ),
      );

  @override
  Future<void> paylasimiKaldir(String id, String eposta) async {
    try {
      final l = await _api.permissions.list(
        id,
        $fields: 'permissions(id, emailAddress, role)',
      );
      for (final p in l.permissions ?? const <drive.Permission>[]) {
        if (p.role != 'owner' &&
            p.emailAddress?.toLowerCase() == eposta.toLowerCase()) {
          await _api.permissions.delete(id, p.id!);
        }
      }
    } on drive.DetailedApiRequestError catch (e) {
      if (e.status != 404) rethrow; // dosya zaten yok
    }
  }

  @override
  Future<void> sil(String id) async {
    try {
      await _api.files.delete(id);
    } on drive.DetailedApiRequestError catch (e) {
      if (e.status != 404) rethrow;
    }
  }

  @override
  Future<String?> anaDosya() => _dene(() async {
    final l = await _api.files.list(
      q:
          "appProperties has { key='$_isaret' and value='ana' } "
          "and trashed = false and 'me' in owners",
      orderBy: 'createdTime',
      pageSize: 1,
      $fields: 'files(id)',
    );
    return l.files?.firstOrNull?.id;
  });

  @override
  String? baglanti(String id) => 'https://drive.google.com/file/d/$id/view';
}
