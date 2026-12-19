import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'label_pdf.dart';

/// Opens the system print dialog with the labels. The PDF is rebuilt for the
/// paper picked in the dialog (D-034): label rolls print one label per page,
/// sheets get the labels tiled.
Future<bool> printLabels(
  List<LabelData> labels,
  LabelSize size, {
  int copies = 1,
}) async {
  try {
    return await Printing.layoutPdf(
      name: 'labels',
      format: PdfPageFormat(
        size.widthMm * PdfPageFormat.mm,
        size.heightMm * PdfPageFormat.mm,
      ),
      usePrinterSettings: true,
      onLayout: (format) =>
          buildLabelsPdf(labels, size, copies: copies, target: format),
    );
  } on Object {
    return false;
  }
}
