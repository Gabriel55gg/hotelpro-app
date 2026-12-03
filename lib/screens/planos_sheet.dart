import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, FunctionException;
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';

// =============================================================================
//  PREÇOS (mude só aqui)
// =============================================================================
class Planos {
  static const double precoMensal = 20.0;
  static const double precoAnual = 200.0; // sugestão: 2 meses grátis. Ajuste se quiser.
  static const int diasTeste = 30;

  static double get anualPorMes => precoAnual / 12;
  static int get economiaPercentual => (100 - (precoAnual / (precoMensal * 12)) * 100).round();
}

enum PlanoTipo { mensal, anual }

enum StatusAssinatura { semPlano, teste, assinante, expirado }

class AssinaturaInfo {
  final StatusAssinatura status;
  final int diasRestantes;
  const AssinaturaInfo(this.status, [this.diasRestantes = 0]);

  /// Lê as colunas trial_inicio, plano_expira_em da tabela `empresas`.
  factory AssinaturaInfo.fromEmpresa(Map<String, dynamic> emp) {
    final agora = DateTime.now();
    DateTime? ler(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

    final expira = ler(emp['plano_expira_em']);
    if (expira != null && expira.isAfter(agora)) {
      return AssinaturaInfo(StatusAssinatura.assinante, expira.difference(agora).inDays);
    }
    final inicio = ler(emp['trial_inicio']);
    if (inicio == null) return const AssinaturaInfo(StatusAssinatura.semPlano);

    final fim = inicio.add(const Duration(days: Planos.diasTeste));
    if (fim.isAfter(agora)) return AssinaturaInfo(StatusAssinatura.teste, fim.difference(agora).inDays + 1);
    return const AssinaturaInfo(StatusAssinatura.expirado);
  }
}

final ValueNotifier<AssinaturaInfo> globalAssinatura = ValueNotifier(const AssinaturaInfo(StatusAssinatura.assinante));

// =============================================================================
//  PAGAMENTO (Google Play Billing) — PONTO DE LIGAÇÃO
// =============================================================================
class ComprasPlay {
  /// Devolve null se a compra deu certo, ou o texto do erro.
  /// TODO: ligar o pacote `in_app_purchase` aqui (veja o LEIAME, passo "Pagamentos").
  static Future<String?> assinar(PlanoTipo plano) async {
    return 'O pagamento pelo Google Play será liberado quando o app estiver publicado e os produtos criados na Play Console.';
  }
}

// =============================================================================
//  QUANDO MOSTRAR
// =============================================================================
/// Chame depois de carregar a pousada. Mostra o balão no primeiro acesso
/// e bloqueia (com opção só de assinar) quando o teste acabou.
Future<void> verificarAssinatura(BuildContext context) async {
  final info = globalAssinatura.value;
  if (info.status == StatusAssinatura.semPlano) {
    await mostrarPlanos(context, obrigatorio: false, testeDisponivel: true);
  } else if (info.status == StatusAssinatura.expirado) {
    await mostrarPlanos(context, obrigatorio: true, testeDisponivel: false);
  }
}

Future<void> mostrarPlanos(BuildContext context, {required bool obrigatorio, required bool testeDisponivel}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: !obrigatorio,
    enableDrag: !obrigatorio,
    backgroundColor: Colors.transparent,
    builder: (_) => PopScope(
      canPop: !obrigatorio,
      child: PlanosSheet(obrigatorio: obrigatorio, testeDisponivel: testeDisponivel),
    ),
  );
}

// =============================================================================
//  FAIXA PARA O MENU LATERAL (mostra os dias que faltam)
// =============================================================================
class AssinaturaFaixa extends StatelessWidget {
  const AssinaturaFaixa({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ValueListenableBuilder<AssinaturaInfo>(
      valueListenable: globalAssinatura,
      builder: (_, info, _) {
        String texto;
        Color cor;
        switch (info.status) {
          case StatusAssinatura.teste:
            texto = 'Teste grátis: ${info.diasRestantes} dia${info.diasRestantes == 1 ? '' : 's'} restante${info.diasRestantes == 1 ? '' : 's'}';
            cor = info.diasRestantes <= 5 ? kAmarelo : c.green;
          case StatusAssinatura.assinante:
            return const SizedBox.shrink();
          case StatusAssinatura.expirado:
            texto = 'Teste encerrado · Assinar';
            cor = c.red;
          case StatusAssinatura.semPlano:
            texto = 'Comece 30 dias grátis';
            cor = c.brand;
        }
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: BotaoAnimado(
            onTap: () => mostrarPlanos(
              context,
              obrigatorio: info.status == StatusAssinatura.expirado,
              testeDisponivel: info.status == StatusAssinatura.semPlano,
            ),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cor, width: c.bw),
              ),
              child: Row(
                children: [
                  const Emo('⭐', tamanho: 18),
                  const SizedBox(width: 10),
                  Expanded(child: Text(texto, style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w800))),
                  Icon(Icons.chevron_right_rounded, color: c.text2),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// =============================================================================
//  O BALÃO
// =============================================================================
class PlanosSheet extends StatefulWidget {
  final bool obrigatorio;
  final bool testeDisponivel;
  const PlanosSheet({super.key, required this.obrigatorio, required this.testeDisponivel});

  @override
  State<PlanosSheet> createState() => _PlanosSheetState();
}

class _PlanosSheetState extends State<PlanosSheet> {
  PlanoTipo _plano = PlanoTipo.anual;
  bool _carregando = false;
  bool _aguardando = false; // esperando o cliente concluir o cartão no Asaas
  Timer? _timer;
  String? _erro;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  static const _beneficios = [
    ('📅', 'Agenda de reservas sem conflito'),
    ('🛏️', 'Quartos e hóspedes ilimitados'),
    ('💰', 'Caixa e relatórios do mês'),
    ('☁️', 'Dados salvos e sincronizados em todos os aparelhos'),
  ];

  String get _precoDepois => _plano == PlanoTipo.mensal
      ? '${moeda(Planos.precoMensal)}/mês'
      : '${moeda(Planos.precoAnual)}/ano (${moeda(Planos.anualPorMes)}/mês)';

  /// Abre a página segura do Asaas para o cliente cadastrar o cartão.
  /// O teste só começa quando o Asaas confirma (aviso recebido pelo servidor).
  Future<void> _comecarTeste() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'criar-checkout',
        body: {'plano': _plano.name},
      ).timeout(const Duration(seconds: 75));

      final data = res.data;
      final url = data is Map ? data['url'] as String? : null;
      if (url == null || url.isEmpty) throw Exception('sem link');

      final abriu = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!mounted) return;
      if (!abriu) {
        setState(() {
          _carregando = false;
          _erro = 'Não consegui abrir a página do cartão. Tente de novo.';
        });
        return;
      }
      setState(() {
        _carregando = false;
        _aguardando = true;
      });
      _iniciarVerificacao();
    } on FunctionException catch (e) {
      if (!mounted) return;
      final det = e.details;
      final msg = det is Map && det['erro'] is String ? det['erro'] as String : null;
      setState(() {
        _carregando = false;
        _erro = msg ?? 'Não foi possível iniciar o pagamento. Tente de novo.';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _carregando = false;
          _erro = 'Não foi possível iniciar o pagamento. Verifique a internet e tente de novo.';
        });
      }
    }
  }

  /// Pergunta ao banco, de tempos em tempos, se o teste já foi liberado.
  void _iniciarVerificacao() {
    _timer?.cancel();
    final limite = DateTime.now().add(const Duration(minutes: 15));
    _timer = Timer.periodic(const Duration(seconds: 4), (t) async {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (DateTime.now().isAfter(limite)) {
        t.cancel();
        setState(() {
          _aguardando = false;
          _erro = 'Não recebemos a confirmação do cartão. Se você concluiu, toque em "Verificar agora".';
        });
        return;
      }
      await _verificarConfirmacao(silencioso: true);
    });
  }

  Future<void> _verificarConfirmacao({bool silencioso = false}) async {
    try {
      final email = Supabase.instance.client.auth.currentUser?.email;
      if (email == null) return;
      final emp = await Supabase.instance.client.from('empresas').select().eq('email', email).maybeSingle();
      if (!mounted) return;
      final info = emp == null ? null : AssinaturaInfo.fromEmpresa(Map<String, dynamic>.from(emp));
      if (info != null && (info.status == StatusAssinatura.teste || info.status == StatusAssinatura.assinante)) {
        _timer?.cancel();
        globalAssinatura.value = info;
        HapticFeedback.mediumImpact();
        final nav = Navigator.of(context);
        final msgr = ScaffoldMessenger.of(context);
        nav.pop();
        msgr.showSnackBar(SnackBar(
          content: const Text('Cartão confirmado! Seu teste de 30 dias começou! 🎉', style: TextStyle(fontWeight: FontWeight.w800)),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ));
      } else if (!silencioso) {
        setState(() => _erro = 'Ainda não recebemos a confirmação. Conclua o cartão na página aberta e tente de novo em instantes.');
      }
    } catch (_) {
      if (!silencioso && mounted) setState(() => _erro = 'Não foi possível verificar agora. Tente de novo.');
    }
  }

  void _cancelarEspera() {
    _timer?.cancel();
    setState(() {
      _aguardando = false;
      _erro = null;
    });
  }

  Future<void> _assinar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final erro = await ComprasPlay.assinar(_plano);
    if (!mounted) return;
    if (erro == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _carregando = false;
        _erro = erro;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final teste = widget.testeDisponivel;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border.all(color: c.border, width: c.bw),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!widget.obrigatorio)
                  Container(width: 44, height: 5, decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(9))),
                const SizedBox(height: 18),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.4, end: 1),
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.elasticOut,
                  builder: (_, v, child) => Transform.scale(scale: v, child: child),
                  child: Container(
                    width: 86,
                    height: 86,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.brandSoft,
                      border: Border.all(color: c.brand, width: c.bw + 1.5),
                      boxShadow: c.hc ? const [] : [BoxShadow(color: c.brand.withValues(alpha: 0.35), blurRadius: 28)],
                    ),
                    child: const Emo('🎁', tamanho: 42),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.obrigatorio ? 'Seu teste grátis acabou' : (teste ? 'Experimente 30 dias grátis' : 'Escolha seu plano'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: c.text),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.obrigatorio
                      ? 'Assine para continuar usando a agenda, os quartos e o caixa.'
                      : (teste ? 'Use tudo sem pagar nada agora. Depois você escolhe como continuar.' : 'Cancele quando quiser, direto na Google Play.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: c.text2, height: 1.4),
                ),
                const SizedBox(height: 18),
                for (var i = 0; i < _beneficios.length; i++)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(milliseconds: 300 + i * 110),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(14 * (1 - v), 0), child: child)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Emo(_beneficios[i].$1, tamanho: 20),
                          const SizedBox(width: 12),
                          Expanded(child: Text(_beneficios[i].$2, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.text))),
                          Icon(Icons.check_circle_rounded, size: 20, color: c.green),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                _cartaoPlano(
                  c,
                  tipo: PlanoTipo.anual,
                  titulo: 'Anual',
                  preco: '${moeda(Planos.precoAnual)}/ano',
                  detalhe: 'só ${moeda(Planos.anualPorMes)} por mês',
                  selo: 'ECONOMIZE ${Planos.economiaPercentual}%',
                ),
                const SizedBox(height: 10),
                _cartaoPlano(
                  c,
                  tipo: PlanoTipo.mensal,
                  titulo: 'Mensal',
                  preco: '${moeda(Planos.precoMensal)}/mês',
                  detalhe: 'sem fidelidade',
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  child: _erro == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Emo('⚠️', tamanho: 14),
                              const SizedBox(width: 6),
                              Expanded(child: Text(_erro!, style: TextStyle(color: c.red, fontSize: 13, fontWeight: FontWeight.w700))),
                            ],
                          ),
                        ),
                ),
                const SizedBox(height: 18),
                if (_aguardando)
                  _blocoAguardando(c)
                else
                BotaoAnimado(
                  onTap: _carregando ? () {} : (teste ? _comecarTeste : _assinar),
                  child: Container(
                    width: double.infinity,
                    height: 58,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: teste ? c.green : c.brand,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: c.hc ? const [] : [BoxShadow(color: (teste ? c.green : c.brand).withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                    child: _carregando
                        ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: textoSobre(teste ? c.green : c.brand)))
                        : Text(
                            teste ? 'COMEÇAR 30 DIAS GRÁTIS' : 'ASSINAR PLANO ${_plano == PlanoTipo.anual ? 'ANUAL' : 'MENSAL'}',
                            style: TextStyle(fontSize: 15, letterSpacing: 0.6, fontWeight: FontWeight.w800, color: textoSobre(teste ? c.green : c.brand)),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  teste ? 'Você cadastra o cartão agora, mas não paga nada hoje. Depois do teste: $_precoDepois.' : 'Cobrança de $_precoDepois pela Google Play.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: c.text2, height: 1.4),
                ),
                if (teste && !widget.obrigatorio) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: (_carregando || _aguardando) ? null : _assinar,
                    style: TextButton.styleFrom(foregroundColor: c.brandDark, minimumSize: const Size(48, 44)),
                    child: const Text('Prefiro assinar agora, sem teste', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                  TextButton(
                    onPressed: (_carregando || _aguardando) ? null : () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(foregroundColor: c.text3, minimumSize: const Size(48, 40)),
                    child: const Text('Agora não', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _blocoAguardando(HotelColors c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.brandSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.brand, width: c.bw),
      ),
      child: Column(
        children: [
          SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.8, color: c.brand)),
          const SizedBox(height: 12),
          Text('Aguardando a confirmação do cartão…',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text)),
          const SizedBox(height: 6),
          Text('Conclua o cadastro na página que abriu. Quando o cartão for aprovado, o teste começa sozinho.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: c.text2, height: 1.4)),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => _verificarConfirmacao(),
            style: TextButton.styleFrom(foregroundColor: c.brandDark, minimumSize: const Size(48, 44)),
            child: const Text('Verificar agora', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          TextButton(
            onPressed: _cancelarEspera,
            style: TextButton.styleFrom(foregroundColor: c.text3, minimumSize: const Size(48, 40)),
            child: const Text('Cancelar', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _cartaoPlano(HotelColors c, {required PlanoTipo tipo, required String titulo, required String preco, required String detalhe, String? selo}) {
    final sel = _plano == tipo;
    return Semantics(
      button: true,
      selected: sel,
      label: 'Plano $titulo, $preco',
      child: BotaoAnimado(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _plano = tipo);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: sel ? c.brandSoft : c.bg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: sel ? c.brand : c.border, width: sel ? 2.4 : c.bw),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: sel ? c.brand : Colors.transparent,
                  border: Border.all(color: sel ? c.brand : c.text3, width: 2),
                ),
                child: sel ? Icon(Icons.check_rounded, size: 16, color: c.onBrand) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(titulo, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                        if (selo != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: c.green, borderRadius: BorderRadius.circular(99)),
                              child: Text(selo, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, letterSpacing: 0.4, fontWeight: FontWeight.w800, color: textoSobre(c.green))),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(detalhe, style: TextStyle(fontSize: 12.5, color: c.text2)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(preco, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text)),
            ],
          ),
        ),
      ),
    );
  }
}