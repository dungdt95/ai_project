import 'dart:convert';

import 'package:xml/xml.dart';

/// Kết quả định dạng / kiểm tra cú pháp JSON hoặc XML.
class FormatResult {
  const FormatResult.ok(this.formatted) : error = null;
  const FormatResult.err(this.error) : formatted = null;

  final String? formatted;
  final String? error;

  bool get isOk => error == null;
}

/// Định dạng đẹp và kiểm tra cú pháp JSON / XML.
class TextFormatUtils {
  TextFormatUtils._();

  static FormatResult formatJson(String input) {
    try {
      final decoded = jsonDecode(input);
      const encoder = JsonEncoder.withIndent('  ');
      return FormatResult.ok(encoder.convert(decoded));
    } on FormatException catch (e) {
      return FormatResult.err('JSON không hợp lệ: ${e.message}');
    } catch (e) {
      return FormatResult.err('JSON không hợp lệ: $e');
    }
  }

  static FormatResult validateJson(String input) {
    try {
      jsonDecode(input);
      return const FormatResult.ok('JSON hợp lệ.');
    } on FormatException catch (e) {
      return FormatResult.err('JSON không hợp lệ: ${e.message}');
    } catch (e) {
      return FormatResult.err('JSON không hợp lệ: $e');
    }
  }

  static FormatResult formatXml(String input) {
    try {
      final doc = XmlDocument.parse(input);
      return FormatResult.ok(doc.toXmlString(pretty: true, indent: '  '));
    } on XmlException catch (e) {
      return FormatResult.err('XML không hợp lệ: ${e.message}');
    } catch (e) {
      return FormatResult.err('XML không hợp lệ: $e');
    }
  }

  static FormatResult validateXml(String input) {
    try {
      XmlDocument.parse(input);
      return const FormatResult.ok('XML hợp lệ.');
    } on XmlException catch (e) {
      return FormatResult.err('XML không hợp lệ: ${e.message}');
    } catch (e) {
      return FormatResult.err('XML không hợp lệ: $e');
    }
  }
}
