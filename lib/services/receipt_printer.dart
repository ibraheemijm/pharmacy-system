import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../domain/receipt.dart';
import 'receipt_pdf.dart';

/// Opens the system print dialog with the receipt (any installed printer).
///
/// The PDF is rebuilt for the paper the user picks in the dialog, so the
/// receipt always matches the real paper width (D-034).
Future<bool> printReceipt(ReceiptData data, ReceiptPaper paper) async {
  try {
    return await Printing.layoutPdf(
      name: data.invoiceNumber,
      format: PdfPageFormat(
        paper.widthMm * PdfPageFormat.mm,
        200 * PdfPageFormat.mm,
      ),
      usePrinterSettings: true,
      onLayout: (format) => buildReceiptPdf(data, paper, target: format),
    );
  } on Object {
    return false;
  }
}
