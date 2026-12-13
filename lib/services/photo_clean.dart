// 写真を送る前に、写真の中にかくれている情報（撮った場所・日時・カメラなど）を消す。
// 写真から家の場所がわからないようにするため。
// 消すもの：JPEG の APP1（Exif / XMP）・APP13（IPTC）・コメント、PNG と WebP の Exif / XMP / 文字のメモ。
// JPEG の向き（Orientation）だけは、写真が横向きにならないように残す。
// Flutter に頼らない、ふつうの Dart だけで書いてある（テストしやすくするため）。
import 'dart:typed_data';

class PhotoClean {
  /// 写真のバイトから、かくれた情報を消したバイトを返す。
  /// 知らない形の写真は、そのまま返す。
  static Uint8List strip(Uint8List b) {
    try {
      if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8) return _jpeg(b);
      if (b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return _png(b);
      if (b.length > 12 && _ascii(b, 0, 4) == 'RIFF' && _ascii(b, 8, 4) == 'WEBP') return _webp(b);
    } catch (_) {
      // 形がこわれていたら、そのまま返す（送れなくなるよりよい）
    }
    return b;
  }

  /// 写真の中に場所の情報（GPS）が残っているか。テスト用。
  static bool hasGps(Uint8List b) {
    if (!(b.length > 3 && b[0] == 0xFF && b[1] == 0xD8)) return false;
    var i = 2;
    while (i + 4 <= b.length) {
      if (b[i] != 0xFF) return false;
      final m = b[i + 1];
      if (m == 0xDA || m == 0xD9) return false;
      final len = (b[i + 2] << 8) | b[i + 3];
      if (m == 0xE1 && _ascii(b, i + 4, 6) == 'Exif\u0000\u0000') {
        final tiff = i + 10;
        final le = b[tiff] == 0x49;
        int u16(int p) => le ? b[p] | (b[p + 1] << 8) : (b[p] << 8) | b[p + 1];
        int u32(int p) => le
            ? b[p] | (b[p + 1] << 8) | (b[p + 2] << 16) | (b[p + 3] << 24)
            : (b[p] << 24) | (b[p + 1] << 16) | (b[p + 2] << 8) | b[p + 3];
        final ifd = tiff + u32(tiff + 4);
        final n = u16(ifd);
        for (var k = 0; k < n; k++) {
          if (u16(ifd + 2 + k * 12) == 0x8825) return true;
        }
      }
      i += 2 + len;
    }
    return false;
  }

  static String _ascii(Uint8List b, int at, int n) {
    if (at + n > b.length) return '';
    return String.fromCharCodes(b.sublist(at, at + n));
  }

  // ---------- JPEG ----------
  static Uint8List _jpeg(Uint8List b) {
    final out = BytesBuilder(copy: false);
    out.add([0xFF, 0xD8]);
    var orient = 1;
    var i = 2;
    var wroteOrient = false;
    while (i < b.length) {
      if (b[i] != 0xFF) {
        // ここに来るのはおかしい形。残りをそのまま足して終わる
        out.add(b.sublist(i));
        break;
      }
      final m = b[i + 1];
      if (m == 0xFF) {
        i++; // 埋め草
        continue;
      }
      if (m == 0xD9 || (m >= 0xD0 && m <= 0xD7) || m == 0x01) {
        out.add([0xFF, m]);
        i += 2;
        continue;
      }
      final len = (b[i + 2] << 8) | b[i + 3];
      final end = i + 2 + len;
      if (end > b.length) {
        out.add(b.sublist(i));
        break;
      }
      if (m == 0xE1) {
        // Exif / XMP：向きだけ読んで、全部すてる
        if (_ascii(b, i + 4, 6) == 'Exif\u0000\u0000') {
          final o = _readOrientation(b, i + 10, end);
          if (o != null) orient = o;
        }
        i = end;
        continue;
      }
      if (m == 0xED || m == 0xFE || (m >= 0xE2 && m <= 0xEF && m != 0xE2 && m != 0xEE)) {
        // APP13（IPTC）、コメント、そのほかの APP（APP2 の色の情報と APP14 は残す）
        i = end;
        continue;
      }
      if (!wroteOrient && m != 0xE0) {
        // APP0（JFIF）のあと、ほかのものの前に、向きだけの Exif を入れる
        if (orient != 1) out.add(_orientApp1(orient));
        wroteOrient = true;
      }
      if (m == 0xDA) {
        // 画像のデータ。ここから先は全部そのまま
        out.add(b.sublist(i));
        break;
      }
      out.add(b.sublist(i, end));
      i = end;
    }
    return out.takeBytes();
  }

  static int? _readOrientation(Uint8List b, int tiff, int end) {
    if (tiff + 8 > end) return null;
    final le = b[tiff] == 0x49 && b[tiff + 1] == 0x49;
    final be = b[tiff] == 0x4D && b[tiff + 1] == 0x4D;
    if (!le && !be) return null;
    int u16(int p) => le ? b[p] | (b[p + 1] << 8) : (b[p] << 8) | b[p + 1];
    int u32(int p) => le
        ? b[p] | (b[p + 1] << 8) | (b[p + 2] << 16) | (b[p + 3] << 24)
        : (b[p] << 24) | (b[p + 1] << 16) | (b[p + 2] << 8) | b[p + 3];
    final ifd = tiff + u32(tiff + 4);
    if (ifd + 2 > end) return null;
    final n = u16(ifd);
    for (var k = 0; k < n; k++) {
      final e = ifd + 2 + k * 12;
      if (e + 12 > end) return null;
      if (u16(e) == 0x0112) {
        final v = u16(e + 8);
        return (v >= 1 && v <= 8) ? v : null;
      }
    }
    return null;
  }

  // 向き（Orientation）だけが入った、いちばん小さな Exif
  static Uint8List _orientApp1(int o) {
    final body = <int>[
      0x45, 0x78, 0x69, 0x66, 0x00, 0x00, // "Exif\0\0"
      0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // TIFF（大きい順）、IFD0 は 8 から
      0x00, 0x01, // 1つだけ
      0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, o, 0x00, 0x00, // Orientation
      0x00, 0x00, 0x00, 0x00, // 次の IFD はない
    ];
    final len = body.length + 2;
    return Uint8List.fromList([0xFF, 0xE1, len >> 8, len & 0xFF, ...body]);
  }

  // ---------- PNG ----------
  static const _pngDrop = {'eXIf', 'tEXt', 'iTXt', 'zTXt', 'tIME'};

  static Uint8List _png(Uint8List b) {
    final out = BytesBuilder(copy: false);
    out.add(b.sublist(0, 8));
    var i = 8;
    while (i + 12 <= b.length) {
      final len = (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
      final type = _ascii(b, i + 4, 4);
      final end = i + 12 + len;
      if (end > b.length) {
        out.add(b.sublist(i));
        return out.takeBytes();
      }
      if (!_pngDrop.contains(type)) out.add(b.sublist(i, end));
      i = end;
      if (type == 'IEND') break;
    }
    return out.takeBytes();
  }

  // ---------- WebP ----------
  static Uint8List _webp(Uint8List b) {
    final chunks = BytesBuilder(copy: false);
    var i = 12;
    while (i + 8 <= b.length) {
      final type = _ascii(b, i, 4);
      final len = b[i + 4] | (b[i + 5] << 8) | (b[i + 6] << 16) | (b[i + 7] << 24);
      final end = i + 8 + len + (len & 1);
      if (end > b.length) return b;
      if (type == 'VP8X') {
        // Exif と XMP があるという印を消す
        final c = Uint8List.fromList(b.sublist(i, end));
        c[8] = c[8] & ~0x0C;
        chunks.add(c);
      } else if (type != 'EXIF' && type != 'XMP ') {
        chunks.add(b.sublist(i, end));
      }
      i = end;
    }
    final body = chunks.takeBytes();
    final size = body.length + 4;
    return Uint8List.fromList([
      ...'RIFF'.codeUnits,
      size & 0xFF, (size >> 8) & 0xFF, (size >> 16) & 0xFF, (size >> 24) & 0xFF,
      ...'WEBP'.codeUnits,
      ...body,
    ]);
  }
}
