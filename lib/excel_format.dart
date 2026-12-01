/// Sayım Excel çıktısının SABİT şablonu (Nebim içe aktarma formatı).
/// Bu başlıklar ve sırası HİÇBİR ZAMAN değişmez. Sayfa adı: "Excel".
const excelSheetName = 'Excel';

const excelHeaders = <String>[
  'Barcode', 'ItemTypeCode', 'ItemCode', 'ColorCode', 'ItemDim1Code', 'ItemDim2Code', 'ItemDim3Code',
  'Qty1', 'Qty2', 'LineDescription', 'PriceCurrencyCode', 'PriceExchangeRate', 'Price', 'PriceVI',
  'DocCurrencyCode', 'LDisRate1', 'LDisRate2', 'LDisRate3', 'LDisRate4', 'LDisRate5', 'UnitOfMeasureCode',
  'PaymentPlanCode', 'SalespersonCode', 'CostCenterCode',
  'ITAtt01', 'ITAtt02', 'ITAtt03', 'ITAtt04', 'ITAtt05', 'ITAtt06', 'ITAtt07', 'ITAtt08', 'ITAtt09', 'ITAtt10',
  'LineSumID', 'LotCode', 'ImportFileNumber', 'ExportFileNumber', 'ProductSerialNumber', 'PurchasePlanCode',
  'BatchCode', 'GLTypeCode', 'ManufactureDate', 'ExpiryDate',
];

// Kolon sıraları (0'dan başlar)
const colBarcode = 0; // A
const colItemType = 1; // B  -> her satırda 1
const colItemCode = 2; // C  -> ürün kodu
const colColor = 3; // D  -> renk kodu
const colDim1 = 4; // E  -> beden
const colQty1 = 7; // H  -> miktar
const colLineDesc = 9; // J  -> Lokasyon - Cihaz adı - Kullanıcı adı
const colUnit = 20; // U  -> her satırda AD
const colAtt01 = 24; // Y  -> ITAtt01'den itibaren ürün bilgileri
