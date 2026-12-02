import 'package:flutter/services.dart';

// =============================================================================
//  FORMATADORES (o que a pessoa consegue digitar em cada campo)
// =============================================================================

/// Dinheiro: só aceita números e mostra na hora como R$ 1.234,56.
/// Os dígitos entram pelo lado dos centavos (digitou 1 → R$ 0,01; 15000 → R$ 150,00).
/// Nunca fica negativo.
class MoedaInputFormatter extends TextInputFormatter {
  /// Quantidade máxima de dígitos (9 = até R$ 9.999.999,99).
  final int maxDigitos;
  const MoedaInputFormatter({this.maxDigitos = 9});

  @override
  TextEditingValue formatEditUpdate(TextEditingValue antigo, TextEditingValue novo) {
    var digitos = novo.text.replaceAll(RegExp(r'\D'), '');
    digitos = digitos.replaceFirst(RegExp(r'^0+'), '');
    if (digitos.length > maxDigitos) digitos = digitos.substring(0, maxDigitos);
    if (digitos.isEmpty) {
      return const TextEditingValue(text: '', selection: TextSelection.collapsed(offset: 0));
    }
    final texto = _formatar(int.parse(digitos));
    return TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: texto.length));
  }

  static String _formatar(int centavosTotal) {
    final reais = centavosTotal ~/ 100;
    final cent = centavosTotal % 100;
    final milhar = reais.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
    return 'R\$ $milhar,${cent.toString().padLeft(2, '0')}';
  }

  /// Texto de um valor já salvo (para preencher o campo ao editar).
  static String deValor(double v) {
    if (v.isNaN || v <= 0) return '';
    return _formatar((v * 100).round());
  }

  /// Lê o valor digitado ("R$ 1.234,56" → 1234.56). Vazio vira 0.
  static double paraValor(String texto) {
    final d = texto.replaceAll(RegExp(r'\D'), '');
    if (d.isEmpty) return 0;
    return int.parse(d) / 100;
  }
}

/// Só números, com limite de tamanho (ex.: número do quarto).
class SomenteNumerosFormatter extends TextInputFormatter {
  final int max;
  const SomenteNumerosFormatter({this.max = 4});

  @override
  TextEditingValue formatEditUpdate(TextEditingValue antigo, TextEditingValue novo) {
    var t = novo.text.replaceAll(RegExp(r'\D'), '');
    if (t.length > max) t = t.substring(0, max);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// Nomes: só letras (com acento), espaço, apóstrofo e hífen. Sem números.
class NomeInputFormatter extends TextInputFormatter {
  final int max;
  const NomeInputFormatter({this.max = 60});

  @override
  TextEditingValue formatEditUpdate(TextEditingValue antigo, TextEditingValue novo) {
    var t = novo.text.replaceAll(RegExp(r"[^A-Za-zÀ-ÖØ-öø-ÿ' \-]"), '');
    t = t.replaceAll(RegExp(r' {2,}'), ' ');
    if (t.startsWith(' ')) t = t.trimLeft();
    if (t.length > max) t = t.substring(0, max);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// Placa: letras maiúsculas e números, até 7 caracteres (ABC1234 ou ABC1D23).
class PlacaInputFormatter extends TextInputFormatter {
  const PlacaInputFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue antigo, TextEditingValue novo) {
    var t = novo.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (t.length > 7) t = t.substring(0, 7);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// Texto livre curto (tipo de quarto, descrição): tira caracteres estranhos e limita o tamanho.
class TextoCurtoFormatter extends TextInputFormatter {
  final int max;
  const TextoCurtoFormatter({this.max = 30});

  @override
  TextEditingValue formatEditUpdate(TextEditingValue antigo, TextEditingValue novo) {
    var t = novo.text.replaceAll(RegExp(r'[<>{}\[\]\\|^~`]'), '');
    t = t.replaceAll(RegExp(r' {2,}'), ' ');
    if (t.startsWith(' ')) t = t.trimLeft();
    if (t.length > max) t = t.substring(0, max);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

// =============================================================================
//  VALIDADORES
// =============================================================================

/// Nome válido: pelo menos 3 letras, sem números.
bool nomeValido(String t) {
  final s = t.trim();
  return s.length >= 3 && RegExp(r"^[A-Za-zÀ-ÖØ-öø-ÿ][A-Za-zÀ-ÖØ-öø-ÿ' \-]*$").hasMatch(s);
}

/// Telefone brasileiro com DDD: 10 ou 11 números.
bool telefoneValido(String t) {
  final d = t.replaceAll(RegExp(r'\D'), '');
  return d.length == 10 || d.length == 11;
}

/// Placa antiga (ABC1234) ou Mercosul (ABC1D23).
bool placaValida(String t) => RegExp(r'^[A-Z]{3}[0-9][A-Z0-9][0-9]{2}$').hasMatch(t.toUpperCase());
