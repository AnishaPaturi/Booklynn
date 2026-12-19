package com.readingsanctuary.api.narration;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Pronunciation normalization layer for academic and scientific narration.
 * It only changes the text sent to speech synthesis. The original document
 * text on screen is never modified.
 */
public final class NarrationTextNormalizer {

    private NarrationTextNormalizer() {}

    private static final Map<String, String> COMPOUNDS = new LinkedHashMap<>();
    static {
        COMPOUNDS.put("H2SO4", "H two S O four");
        COMPOUNDS.put("H2O2", "H two O two");
        COMPOUNDS.put("H2O", "H two O");
        COMPOUNDS.put("CO2", "C O two");
        COMPOUNDS.put("CO", "C O");
        COMPOUNDS.put("NaCl", "sodium chloride");
        COMPOUNDS.put("HCl", "hydrochloric acid");
        COMPOUNDS.put("NaOH", "sodium hydroxide");
        COMPOUNDS.put("CaCO3", "calcium carbonate");
        COMPOUNDS.put("NaHCO3", "sodium bicarbonate");
        COMPOUNDS.put("NH3", "N H three");
        COMPOUNDS.put("CH4", "C H four");
        COMPOUNDS.put("O2", "O two");
        COMPOUNDS.put("N2", "N two");
        COMPOUNDS.put("H2", "H two");
        COMPOUNDS.put("C6H12O6", "C six H twelve O six");
        COMPOUNDS.put("HCO3", "H C O three");
    }

    private static final Map<String, String> GREEK = new LinkedHashMap<>();
    static {
        GREEK.put("ΔH", "delta H");
        GREEK.put("ΔG", "delta G");
        GREEK.put("ΔS", "delta S");
        GREEK.put("Δ", "delta ");
        GREEK.put("α", "alpha");
        GREEK.put("β", "beta");
        GREEK.put("γ", "gamma");
        GREEK.put("δ", "delta");
        GREEK.put("θ", "theta");
        GREEK.put("λ", "lambda");
        GREEK.put("μ", "mu");
        GREEK.put("π", "pi");
        GREEK.put("σ", "sigma");
        GREEK.put("ω", "omega");
        GREEK.put("Ω", "omega");
    }

    private static final Map<String, String> UNITS = new LinkedHashMap<>();
    static {
        UNITS.put("°C", "degrees Celsius");
        UNITS.put("°F", "degrees Fahrenheit");
        UNITS.put("mL", "milliliters");
        UNITS.put("ml", "milliliters");
        UNITS.put("kg", "kilograms");
        UNITS.put("mg", "milligrams");
        UNITS.put("km", "kilometers");
        UNITS.put("cm", "centimeters");
        UNITS.put("mm", "millimeters");
        UNITS.put("°", " degrees");
        UNITS.put("mol", "moles");
        UNITS.put("M", "molar");
    }

    private static final Map<Character, String> SUBSCRIPT_DIGITS = Map.of(
            '₀', " zero", '₁', " one", '₂', " two", '₃', " three", '₄', " four",
            '₅', " five", '₆', " six", '₇', " seven", '₈', " eight", '₉', " nine");
    private static final Map<Character, String> SUPERSCRIPT_DIGITS = Map.of(
            '⁰', " zero", '¹', " one", '²', " two", '³', " three", '⁴', " four",
            '⁵', " five", '⁶', " six", '⁷', " seven", '⁸', " eight", '⁹', " nine");

    private static final Pattern TEMPERATURE = Pattern.compile(
            "(-?\\d+(?:\\.\\d+)?)\\s*°\\s*([CF])");
    private static final Pattern POWER_OF_TEN = Pattern.compile(
            "10([⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻]+)");
    private static final Pattern SUPERSCRIPT_AFTER_VAR = Pattern.compile(
            "([A-Za-z0-9])+([⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻]+)");
    private static final Pattern FORMULA = Pattern.compile(
            "(?<![A-Za-z0-9])((?:[A-Z][a-z]?\\d*|\\([A-Z][a-z]?\\d*\\)\\d*)+(?:[⁺⁻])?)(?![A-Za-z0-9])");

    /**
     * Normalize text for speech synthesis. Custom corrections are applied in order
     * before the built-in scientific rules.
     */
    public static String normalize(String text, List<Map<String, String>> customCorrections) {
        if (text == null || text.isBlank()) return text == null ? "" : text;
        String result = text;
        if (customCorrections != null) {
            for (Map<String, String> correction : customCorrections) {
                String pattern = correction.get("pattern");
                String replacement = correction.get("replacement");
                if (pattern == null || pattern.isBlank() || replacement == null) continue;
                boolean matchCase = "true".equalsIgnoreCase(String.valueOf(correction.get("matchCase")))
                        || "1".equals(String.valueOf(correction.get("matchCase")));
                int flags = matchCase ? 0 : Pattern.CASE_INSENSITIVE | Pattern.UNICODE_CASE;
                try {
                    result = Pattern.compile(Pattern.quote(pattern), flags)
                            .matcher(result).replaceAll(Matcher.quoteReplacement(replacement));
                } catch (RuntimeException ignored) {
                    // A malformed custom rule must never break narration.
                }
            }
        }
        result = normalizeTemperatures(result);
        result = normalizePowers(result);
        result = normalizeFormulas(result);
        result = normalizeSuperscriptsAndSubscripts(result);
        result = normalizeGreek(result);
        return collapseSpaces(result);
    }

    private static String normalizeTemperatures(String input) {
        Matcher m = TEMPERATURE.matcher(input);
        StringBuffer sb = new StringBuffer();
        while (m.find()) {
            String unit = "F".equals(m.group(2)) ? " degrees Fahrenheit" : " degrees Celsius";
            String replacement = numberToWords(m.group(1)) + unit;
            m.appendReplacement(sb, Matcher.quoteReplacement(replacement));
        }
        m.appendTail(sb);
        return sb.toString();
    }

    private static String normalizePowers(String input) {
        Matcher m = POWER_OF_TEN.matcher(input);
        StringBuffer sb = new StringBuffer();
        while (m.find()) {
            String exponent = superscriptWords(m.group(1), false);
            m.appendReplacement(sb, Matcher.quoteReplacement("ten to the power of" + exponent));
        }
        m.appendTail(sb);
        return sb.toString();
    }

    private static String normalizeSuperscriptsAndSubscripts(String input) {
        StringBuilder out = new StringBuilder(input.length() + 32);
        for (int i = 0; i < input.length(); i++) {
            char c = input.charAt(i);
            if (SUBSCRIPT_DIGITS.containsKey(c)) {
                out.append(SUBSCRIPT_DIGITS.get(c));
            } else if (SUPERSCRIPT_DIGITS.containsKey(c)) {
                out.append(SUPERSCRIPT_DIGITS.get(c));
            } else if (c == '⁻') {
                out.append(" minus");
            } else if (c == '⁺') {
                out.append(" plus");
            } else {
                out.append(c);
            }
        }
        return out.toString();
    }

    private static String normalizeFormulas(String input) {
        // First handle compounds written either with Unicode subscripts or ASCII digits.
        String canonical = canonicalFormula(input);
        Matcher compound = FORMULA.matcher(canonical);
        StringBuffer sb = new StringBuffer();
        while (compound.find()) {
            String token = compound.group(1);
            String spoken = COMPOUNDS.get(token);
            if (spoken == null) {
                spoken = spellFormula(token);
            }
            compound.appendReplacement(sb, Matcher.quoteReplacement(spoken));
        }
        compound.appendTail(sb);
        return sb.toString();
    }

    private static String canonicalFormula(String input) {
        StringBuilder out = new StringBuilder(input.length());
        Map<Character, Character> sub = Map.of('₀','0','₁','1','₂','2','₃','3','₄','4','₅','5','₆','6','₇','7','₈','8','₉','9');
        for (int i = 0; i < input.length(); i++) {
            char c = input.charAt(i);
            out.append(sub.getOrDefault(c, c));
        }
        return out.toString();
    }

    private static String spellFormula(String token) {
        if (token.length() < 2) return token;
        StringBuilder sb = new StringBuilder();
        int i = 0;
        while (i < token.length()) {
            char c = token.charAt(i);
            if (c == '(' || c == ')') { i++; continue; }
            if (Character.isLetter(c)) {
                String symbol = "" + c;
                if (i + 1 < token.length() && Character.isLowerCase(token.charAt(i + 1))) {
                    symbol += token.charAt(i + 1);
                    i++;
                }
                i++;
                if (sb.length() > 0) sb.append(' ');
                sb.append(symbol);
            } else if (Character.isDigit(c)) {
                int start = i;
                while (i < token.length() && Character.isDigit(token.charAt(i))) i++;
                sb.append(' ').append(numberToWords(token.substring(start, i)));
            } else {
                i++;
            }
        }
        return sb.toString().trim();
    }

    private static String normalizeGreek(String input) {
        String result = input;
        for (Map.Entry<String, String> entry : GREEK.entrySet()) {
            result = result.replace(entry.getKey(), entry.getValue());
        }
        return result;
    }

    private static String superscriptWords(String symbols, boolean leadingSpace) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < symbols.length(); i++) {
            char c = symbols.charAt(i);
            if (c == '⁻') sb.append(" minus");
            else if (c == '⁺') sb.append(" plus");
            else if (SUPERSCRIPT_DIGITS.containsKey(c)) sb.append(SUPERSCRIPT_DIGITS.get(c));
        }
        String value = sb.toString().trim();
        return (leadingSpace && !value.isEmpty() ? " " : " ") + value;
    }

    /** Convert an integer or decimal number string to spoken English words. */
    public static String numberToWords(String raw) {
        if (raw == null || raw.isBlank()) return "";
        boolean negative = raw.startsWith("-");
        String value = negative ? raw.substring(1) : raw;
        String[] parts = value.split("\\.", 2);
        String whole;
        try {
            long n = Long.parseLong(parts[0]);
            whole = integerToWords(n);
        } catch (NumberFormatException e) {
            whole = parts[0];
        }
        StringBuilder sb = new StringBuilder();
        if (negative) sb.append("minus ");
        sb.append(whole);
        if (parts.length == 2 && !parts[1].isEmpty()) {
            sb.append(" point");
            for (int i = 0; i < parts[1].length(); i++) {
                sb.append(' ').append(digitWord(parts[1].charAt(i)));
            }
        }
        return sb.toString();
    }

    private static String integerToWords(long n) {
        if (n < 0) return "minus " + integerToWords(-n);
        if (n < 20) return ONES[(int) n];
        if (n < 100) {
            long tens = n / 10;
            long rest = n % 10;
            return TENS[(int) tens] + (rest > 0 ? "-" + ONES[(int) rest] : "");
        }
        if (n < 1000) {
            long hundreds = n / 100;
            long rest = n % 100;
            return ONES[(int) hundreds] + " hundred" + (rest > 0 ? " " + integerToWords(rest) : "");
        }
        long[] scales = {1_000_000_000_000L, 1_000_000_000L, 1_000_000L, 1000L};
        String[] names = {"trillion", "billion", "million", "thousand"};
        for (int i = 0; i < scales.length; i++) {
            if (n >= scales[i]) {
                long lead = n / scales[i];
                long rest = n % scales[i];
                return integerToWords(lead) + " " + names[i] + (rest > 0 ? " " + integerToWords(rest) : "");
            }
        }
        return Long.toString(n);
    }

    private static final String[] ONES = {
            "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
            "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
            "seventeen", "eighteen", "nineteen"};
    private static final String[] TENS = {
            "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"};

    private static String digitWord(char c) {
        return c >= '0' && c <= '9' ? ONES[c - '0'] : String.valueOf(c);
    }

    private static String collapseSpaces(String input) {
        return input.replaceAll("[ \\t]{2,}", " ").replaceAll(" +([.,;:!?])", "$1");
    }
}
