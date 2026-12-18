package com.quanlychitieu.app

import java.text.Normalizer
import java.util.Locale
import kotlin.math.roundToLong

/**
 * Bộ lọc thông báo giao dịch trừ tiền (chi tiêu) đồng bộ với parser phía Dart.
 *
 * Chỉ trả về số tiền (đồng, > 0) khi thông báo là giao dịch trừ tiền thực sự,
 * loại bỏ OTP, quảng cáo/ưu đãi, cảnh báo đăng nhập và thông báo cộng tiền.
 */
object BankExpenseFilter {

    private val COMBINING_MARKS_REGEX = Regex("\\p{InCombiningDiacriticalMarks}+")
    private val NON_ALNUM_REGEX = Regex("[^a-z0-9]+")
    private val OTP_WORD_REGEX = Regex("\\botp\\b")

    private val MEMO_FIELD_REGEX = Regex(
        "(?:^|[\\s|.,;])(?:noi dung(?:\\s+(?:gd|chuyen khoan|ck))?|nd|dien giai|ref)\\s*[:\\-]\\s*([^\\n|]+)",
    )
    private val BALANCE_SEGMENT_REGEX = Regex(
        "(?<!bien dong )(?<!thay doi )\\b(?:sd|so du(?:\\s+(?:hien tai|cuoi|kha dung))?|balance)\\s*[:\\-]?\\s*[+\\-]?\\s*(?:vnd\\s*)?[\\d.,]+\\s*(?:vnd|d)?",
    )
    private val PLUS_AMOUNT_REGEX = Regex(
        "(?:^|[\\s|:(,])(?:\\+\\s*(?:vnd\\s*)?|vnd\\s*\\+\\s*)\\d[\\d.,]*",
    )

    private val LABELED_MINUS_REGEX = Regex(
        "(?:gd|ps|so tien gd|so tien|bien dong(?:\\s+so du)?|thay doi|thanh toan|ghi no)\\s*[:\\-]?\\s*-\\s*(?:vnd\\s*)?([\\d.,]+)\\s*(?:vnd|d)?\\b",
    )
    private val STANDALONE_MINUS_CURRENCY_PREFIX_REGEX = Regex(
        "(?:^|[\\s|:(])(?:-\\s*vnd\\s*|vnd\\s*-\\s*)(\\d{1,3}(?:[.,]\\d{3})+|\\d+)(?=\\s|$|[|.,;)])",
    )
    private val STANDALONE_MINUS_WITH_CURRENCY_REGEX = Regex(
        "(?:^|[\\s|:(])-\\s*(\\d{1,3}(?:[.,]\\d{3})+|\\d+)\\s*(?:vnd|d)(?=\\s|$|[|.,;)])",
    )
    private val STANDALONE_MINUS_GROUPED_REGEX = Regex(
        "(?:^|[\\s|:(])-\\s*(\\d{1,3}(?:[.,]\\d{3})+)(?=\\s|$|[|.,;)])",
    )
    private val DEBIT_VERB_AMOUNT_REGEX = Regex(
        "(?:thanh toan|chuyen tien(?:\\s+thanh cong)?|ghi no|rut tien|chi tieu|tra tien|mua hang)\\b[^.\\n|]{0,80}?\\b(?:vnd\\s*(\\d[\\d.,]*)|(\\d[\\d.,]*)\\s*(?:vnd|d))\\b",
    )
    private val DEBIT_SO_TIEN_REGEX = Regex(
        "\\bso tien(?:\\s+(?:gd|thanh toan|giao dich))?\\s*[:\\-]?\\s*(?:vnd\\s*(\\d[\\d.,]*)|(\\d[\\d.,]*)\\s*(?:vnd|d))\\b",
    )

    private val AMOUNT_EXTRACTORS = listOf(
        LABELED_MINUS_REGEX,
        STANDALONE_MINUS_CURRENCY_PREFIX_REGEX,
        STANDALONE_MINUS_WITH_CURRENCY_REGEX,
        STANDALONE_MINUS_GROUPED_REGEX,
        DEBIT_VERB_AMOUNT_REGEX,
    )

    private val COMMA_THOUSANDS_REGEX = Regex("^\\d{1,3}(,\\d{3})+(\\.\\d{1,2})?$")
    private val DOT_THOUSANDS_REGEX = Regex("^\\d{1,3}(\\.\\d{3})+(,\\d{1,2})?$")
    private val PLAIN_DECIMAL_REGEX = Regex("^\\d+([.,]\\d{1,2})?$")
    private val SEPARATOR_REGEX = Regex("[.,]")

    private val NOISE_PHRASES = listOf(
        "ma xac thuc",
        "ma bao mat",
        "ma giao dich otp",
        "verification",
        "verify code",
        "passcode",
        "smart otp",
        "uu dai",
        "khuyen mai",
        "voucher",
        "hoan tien len den",
        "mo the",
        "vay tieu dung",
        "tang ngay",
        "giam ngay",
        "san deal",
        "flash sale",
        "dang nhap",
        "thiet bi moi",
        "doi mat khau",
        "quay so",
        "trung thuong",
        "gui tiet kiem",
        "lai suat",
    )

    private val CREDIT_PHRASES = listOf(
        "ghi co",
        "nhan tien",
        "nhan duoc",
        "da nhan",
        "duoc cong",
        "cong tien",
        "so du tang",
        "tien vao",
        "hoan tien",
        "nap tien",
        "chuyen den",
    )

    private val DEBIT_CUES = listOf(
        "thanh toan",
        "chuyen tien",
        "ghi no",
        "rut tien",
        "chi tieu",
        "tra tien",
        "mua hang",
        "giao dich the",
    )

    /**
     * Trích xuất số tiền chi tiêu (VND, làm tròn `Long`) từ thông báo ngân hàng.
     * Trả về `null` nếu thông báo là nhiễu, cộng tiền, hoặc không có số tiền trừ hợp lệ.
     */
    fun extractDebitAmount(title: String, body: String): Long? {
        val rawTitle = title.trim()
        val rawBody = body.trim()
        if (rawTitle.isEmpty() && rawBody.isEmpty()) return null

        val combined = when {
            rawTitle.isEmpty() -> rawBody
            rawBody.isEmpty() -> rawTitle
            else -> "$rawTitle\n$rawBody"
        }
        val folded = foldVietnamese(combined)

        if (isNoiseNotification(folded)) return null

        // Tách bỏ đoạn nội dung chuyển khoản (ND:) để từ khóa/số tiền do người dùng nhập
        // không làm nhầm hướng giao dịch hoặc số tiền giao dịch.
        val memoMatch = MEMO_FIELD_REGEX.find(folded)
        val headerOnly = if (memoMatch == null) {
            folded
        } else {
            blankRange(folded, memoMatch.range)
        }

        // Xóa đoạn số dư (SD:, Số dư:, Balance:) trước khi dò dấu +/- và số tiền.
        val cleanHeader = BALANCE_SEGMENT_REGEX.replace(headerOnly, " ")

        if (isCreditOrIncoming(cleanHeader)) return null

        val amount = extractExpenseAmount(cleanHeader) ?: return null
        if (amount.isNaN() || amount.isInfinite() || amount <= 0.0) return null
        val rounded = amount.roundToLong()
        return if (rounded > 0L) rounded else null
    }

    /**
     * Định dạng số tiền VND bằng dấu chấm phân tách hàng nghìn + `"đ"` (VD: `150000L` -> `"150.000đ"`).
     */
    fun formatVnd(amount: Long): String {
        val isNegative = amount < 0L
        val digits = if (isNegative) amount.toString().substring(1) else amount.toString()
        val sb = StringBuilder(digits.length + digits.length / 3 + 2)
        if (isNegative) sb.append('-')
        val len = digits.length
        for (i in 0 until len) {
            if (i > 0 && (len - i) % 3 == 0) {
                sb.append('.')
            }
            sb.append(digits[i])
        }
        sb.append('đ')
        return sb.toString()
    }

    private fun foldVietnamese(input: String): String {
        val lower = input.lowercase(Locale.ROOT)
            .replace('đ', 'd')
            .replace('\u2212', '-')
            .replace('\u2013', '-')
            .replace('\u2014', '-')
        val normalized = Normalizer.normalize(lower, Normalizer.Form.NFD)
        return COMBINING_MARKS_REGEX.replace(normalized, "")
    }

    private fun blankRange(text: String, range: IntRange): String {
        val chars = text.toCharArray()
        for (i in range.first..range.last) {
            if (i in chars.indices) {
                chars[i] = ' '
            }
        }
        return String(chars)
    }

    private fun padded(folded: String): String =
        " ${NON_ALNUM_REGEX.replace(folded, " ").trim()} "

    private fun containsPhrase(padded: String, phrase: String): Boolean =
        padded.contains(" $phrase ")

    private fun isNoiseNotification(folded: String): Boolean {
        if (OTP_WORD_REGEX.containsMatchIn(folded)) return true
        val paddedText = padded(folded)
        return NOISE_PHRASES.any { containsPhrase(paddedText, it) }
    }

    private fun isCreditOrIncoming(cleanHeader: String): Boolean {
        if (PLUS_AMOUNT_REGEX.containsMatchIn(cleanHeader)) return true
        val paddedText = padded(cleanHeader)
        return CREDIT_PHRASES.any { containsPhrase(paddedText, it) }
    }

    private fun extractExpenseAmount(cleanHeader: String): Double? {
        for (regex in AMOUNT_EXTRACTORS) {
            val match = regex.find(cleanHeader)
            if (match != null) {
                val parsed = extractMatchedAmount(match)
                if (parsed != null) return parsed
            }
        }

        val paddedText = padded(cleanHeader)
        val hasDebitCue = DEBIT_CUES.any { containsPhrase(paddedText, it) }
        if (hasDebitCue) {
            val match = DEBIT_SO_TIEN_REGEX.find(cleanHeader)
            if (match != null) {
                val parsed = extractMatchedAmount(match)
                if (parsed != null) return parsed
            }
        }
        return null
    }

    private fun extractMatchedAmount(match: MatchResult): Double? {
        for (i in 1 until match.groupValues.size) {
            val raw = match.groupValues[i]
            if (raw.isNotEmpty()) {
                val parsed = parseVndAmount(raw)
                if (parsed != null && parsed > 0.0) return parsed
            }
        }
        return null
    }

    private fun parseVndAmount(raw: String): Double? {
        val s = raw.trim()
        if (s.isEmpty()) return null

        if (COMMA_THOUSANDS_REGEX.matches(s)) {
            return s.replace(",", "").toDoubleOrNull()
        }
        if (DOT_THOUSANDS_REGEX.matches(s)) {
            return s.replace(".", "").replace(',', '.').toDoubleOrNull()
        }
        if (PLAIN_DECIMAL_REGEX.matches(s)) {
            return s.replace(',', '.').toDoubleOrNull()
        }
        return SEPARATOR_REGEX.replace(s, "").toDoubleOrNull()
    }
}
