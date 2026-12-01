import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'excel_format.dart';
import 'main.dart';

/// Sayım satırlarından sabit 44 kolonlu Excel şablonunu üretir.
/// [ordered]: okutma sırasıyla (EN ESKİ önce). Miktarı 0 olan satırlar yazılmaz.
Uint8List buildExcelBytes(List<L> ordered, String device, String user) {
  final x = Excel.createExcel();
  x.rename('Sheet1', excelSheetName);
  final sh = x[excelSheetName];
  final n = excelHeaders.length;
  final gray = CellStyle(backgroundColorHex: ExcelColor.fromHexString('#D3D3D3'));
  final red = CellStyle(backgroundColorHex: ExcelColor.fromHexString('#FFC7CE'), fontColorHex: ExcelColor.fromHexString('#9C0006'));
  sh.appendRow(excelHeaders.map((e) => TextCellValue(e)).toList());
  for (var c = 0; c < n; c++) {
    sh.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0)).cellStyle = gray;
  }
  CellValue? cv(dynamic c) => (c == null || c == '') ? null : (c is int ? IntCellValue(c) : TextCellValue('$c'));
  for (final l in ordered) {
    if (l.q <= 0) continue;
    final v = l.undef ? null : byBarcode[l.bc];
    final a = v?.a ?? List.filled(8, '');
    final row = List<dynamic>.filled(n, null);
    row[colBarcode] = l.bc;
    row[colItemType] = 1;
    row[colItemCode] = v?.code;
    row[colColor] = v?.color;
    row[colDim1] = v?.size;
    row[colQty1] = l.q;
    row[colLineDesc] = '${l.loc} - $device - $user';
    row[colUnit] = 'AD';
    // ITAtt01..ITAtt10: ürün adı, özellik 1-4 (kod+ad), depo
    final att = [v?.name, a[0], a[1], a[2], a[3], a[4], a[5], a[6], a[7], l.dep];
    for (var i = 0; i < att.length; i++) {
      row[colAtt01 + i] = att[i];
    }
    sh.appendRow(row.map(cv).toList());
    if (v == null) {
      for (var c = 0; c < n; c++) {
        sh.cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: sh.maxRows - 1)).cellStyle = red;
      }
    }
  }
  return Uint8List.fromList(x.encode()!);
}

/// Kaydedilecek yeri kullanıcıya sorar. Döner: kaydedilen yol, iptal/hata ise ''.
Future<String> pickAndSaveExcel(String name, Uint8List bytes) async {
  try {
    final picked = await FilePicker.platform.saveFile(
        dialogTitle: 'Excel dosyasını nereye kaydedeceksiniz?',
        fileName: name,
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: ['xlsx']);
    return picked ?? '';
  } catch (_) {
    return '';
  }
}
