/// Data of a printed receipt (P4-09). Pure: no database, no Flutter.
enum ReceiptPaper {
  mm58(58),
  mm80(80);

  const ReceiptPaper(this.widthMm);

  final int widthMm;

  static ReceiptPaper fromSetting(String? v) =>
      v == '58' ? ReceiptPaper.mm58 : ReceiptPaper.mm80;
}

class ReceiptLine {
  const ReceiptLine({
    required this.name,
    required this.unitName,
    required this.quantity,
    required this.unitPrice,
    required this.total,
  });

  final String name;
  final String unitName;
  final int quantity;
  final int unitPrice;
  final int total;
}

class ReceiptData {
  const ReceiptData({
    required this.pharmacyName,
    this.phone,
    this.footer,
    required this.invoiceNumber,
    required this.issuedAt,
    this.cashierName,
    this.customerName,
    required this.lines,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.cash,
    required this.bank,
    required this.due,
    this.change,
  });

  final String pharmacyName;
  final String? phone;
  final String? footer;
  final String invoiceNumber;
  final DateTime issuedAt;
  final String? cashierName;
  final String? customerName;
  final List<ReceiptLine> lines;
  final int subtotal;
  final int discount;
  final int total;

  /// Cash that stayed in the drawer / bank amount / unpaid remainder.
  final int cash;
  final int bank;
  final int due;

  /// Only known right after the sale (not stored); null on reprints.
  final int? change;
}

/// Merges invoice items that differ only by batch (one product sold from
/// two batches prints as ONE line).
List<ReceiptLine> mergeReceiptLines(List<ReceiptLine> raw) {
  final out = <String, ReceiptLine>{};
  for (final l in raw) {
    final key = '${l.name}|${l.unitName}|${l.unitPrice}';
    final prev = out[key];
    out[key] = prev == null
        ? l
        : ReceiptLine(
            name: l.name,
            unitName: l.unitName,
            quantity: prev.quantity + l.quantity,
            unitPrice: l.unitPrice,
            total: prev.total + l.total,
          );
  }
  return out.values.toList();
}
