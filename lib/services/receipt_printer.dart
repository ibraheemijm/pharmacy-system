import 'package:printing/printing.dart';

import '../domain/receipt.dart';
import 'receipt_pdf.dart';

/// Opens the system print dialog with the receipt (any installed printer).
Future<bool> printReceipt(ReceiptData data, ReceiptPaper paper) async {
  try {
    final bytes = await buildReceiptPdf(data, paper);
    return await Printing.layoutPdf(
      name: data.invoiceNumber,
      format: receiptFormatFromPdf(bytes, paper),
      onLayout: (_) async => bytes,
    );
  } on Object {
    return false;
  }
}
