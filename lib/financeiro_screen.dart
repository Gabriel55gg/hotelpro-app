import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'formatadores.dart';
import 'main.dart';
import 'models/quartos.dart';
import 'models/reserva.dart' show soDia;

const _mesesCurto = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const _diasSemanaCurto = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

String _dm(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String _pct(double v) => '${v.toStringAsFixed(v.abs() >= 10 ? 0 : 1).replaceAll('.', ',')}%';

// =============================================================================
//  CÁLCULOS
// =============================================================================
class _Resumo {
  final double caixa;
  final List<double> entMeses; // 6 meses, do mais antigo ao atual
  final List<double> saiMeses;
  final List<DateTime> meses;
  final int estadiasMes;
  final double maiorGasto;
  final String maiorGastoDesc;
  final DateTime? primeira;

  _Resumo({
    required this.caixa,
    required this.entMeses,
    required this.saiMeses,
    required this.meses,
    required this.estadiasMes,
    required this.maiorGasto,
    required this.maiorGastoDesc,
    required this.primeira,
  });

  double get entMes => entMeses[5];
  double get saiMes => saiMeses[5];
  double get lucroMes => entMes - saiMes;
  double get entAnt => entMeses[4];
  double get saiAnt => saiMeses[4];
  double get lucroAnt => entAnt - saiAnt;

  /// Variação do lucro contra o mês passado (null se não dá para comparar).
  double? get variacaoLucro {
    if (lucroAnt == 0) return null;
    return (lucroMes - lucroAnt) / lucroAnt.abs() * 100;
  }

  double? variacao(double atual, double ant) => ant == 0 ? null : (atual - ant) / ant * 100;

  factory _Resumo.de(List<TransacaoFinanceira> l, DateTime agora) {
    final meses = [for (var i = 5; i >= 0; i--) DateTime(agora.year, agora.month - i)];
    final ent = List<double>.filled(6, 0);
    final sai = List<double>.filled(6, 0);
    var caixa = 0.0;
    var estadias = 0;
    var maior = 0.0;
    var maiorDesc = '';
    DateTime? primeira;

    for (final t in l) {
      caixa += t.tipo == 'Entrada' ? t.valor : -t.valor;
      if (primeira == null || t.data.isBefore(primeira)) primeira = t.data;
      final idx = (t.data.year - meses[0].year) * 12 + t.data.month - meses[0].month;
      if (idx < 0 || idx > 5) continue;
      if (t.tipo == 'Entrada') {
        ent[idx] += t.valor;
        if (idx == 5) estadias++;
      } else {
        sai[idx] += t.valor;
        if (idx == 5 && t.valor > maior) {
          maior = t.valor;
          maiorDesc = t.descricao;
        }
      }
    }
    return _Resumo(
      caixa: caixa,
      entMeses: ent,
      saiMeses: sai,
      meses: meses,
      estadiasMes: estadias,
      maiorGasto: maior,
      maiorGastoDesc: maiorDesc,
      primeira: primeira,
    );
  }
}

/// Caixa acumulado ao fim de cada um dos últimos [n] dias.
({List<double> valores, List<DateTime> dias}) _serieCaixa(List<TransacaoFinanceira> l, int n) {
  final hoje = soDia(DateTime.now());
  final ini = DateTime(hoje.year, hoje.month, hoje.day - (n - 1));
  var acum = 0.0;
  final delta = List<double>.filled(n, 0);
  for (final t in l) {
    final d = soDia(t.data);
    final s = t.tipo == 'Entrada' ? t.valor : -t.valor;
    if (d.isBefore(ini)) {
      acum += s;
    } else {
      final i = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(ini.year, ini.month, ini.day)).inDays;
      if (i >= 0 && i < n) delta[i] += s;
    }
  }
  final valores = <double>[];
  final dias = <DateTime>[];
  for (var i = 0; i < n; i++) {
    acum += delta[i];
    valores.add(acum);
    dias.add(DateTime(ini.year, ini.month, ini.day + i));
  }
  return (valores: valores, dias: dias);
}

// =============================================================================
//  TELA
// =============================================================================
class FinanceiroScreenTab extends StatefulWidget {
  const FinanceiroScreenTab({super.key});

  @override
  State<FinanceiroScreenTab> createState() => _FinanceiroScreenTabState();
}

class _FinanceiroScreenTabState extends State<FinanceiroScreenTab> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();
  late final Animation<double> _prog = CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic);

  bool _ocultar = false;
  int _periodo = 1; // 0 = 7 dias, 1 = 30 dias, 2 = 90 dias
  int _mesSel = 5;
  int? _pontoSel;
  int? _fatiaSel;
  int _filtroLista = 0; // 0 todas, 1 entradas, 2 saídas
  bool _verMais = false;

  static const _dias = [7, 30, 90];

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _reanimar() => _anim.forward(from: 0);

  String _v(double v) => _ocultar ? 'R\$ ••••' : moeda(v);

  // ───────────────────── BUILD ─────────────────────
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final l = globalGerenciador.historicoCaixa;
    final r = _Resumo.de(l, DateTime.now());

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              _Entra(0, _topo(c)),
              const SizedBox(height: 16),
              _Entra(1, _hero(c, r, l)),
              const SizedBox(height: 14),
              if (l.isEmpty)
                _Entra(2, HCard(child: estadoVazio(context, '💰', 'Nada no caixa ainda', 'Quando você fizer um check-out ou registrar um gasto, tudo aparece aqui com gráficos.')))
              else ...[
                _Entra(2, _kpis(c, r)),
                const SizedBox(height: 14),
                _Entra(3, _cardBarras(c, r)),
                const SizedBox(height: 14),
                _Entra(4, _cardLinha(c, l)),
                const SizedBox(height: 14),
                _Entra(5, _cardDonut(c, l)),
                const SizedBox(height: 14),
                _Entra(6, _cardSemana(c, l)),
              ],
              const SizedBox(height: 14),
              _Entra(7, _cardLista(c, l)),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────── TOPO ─────────────────────
  Widget _topo(HotelColors c) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Financeiro', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: c.text)),
              Text('${_mesesCurto[DateTime.now().month - 1]} de ${DateTime.now().year} · visão geral', style: TextStyle(fontSize: 13, color: c.text2)),
            ],
          ),
        ),
        _botaoTopo(c, _ocultar ? Icons.visibility_off_rounded : Icons.visibility_rounded, _ocultar ? 'Mostrar valores' : 'Ocultar valores', () => setState(() => _ocultar = !_ocultar)),
        const SizedBox(width: 8),
        _botaoTopo(c, Icons.auto_awesome_rounded, 'Abrir assistente financeiro', () => abrirAssistenteFinanceiro(context)),
        const SizedBox(width: 8),
        BotaoSolido(label: 'Gasto', glifo: '+', color: c.brand, onTap: _novoGasto),
      ],
    );
  }

  Widget _botaoTopo(HotelColors c, IconData ic, String rotulo, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: rotulo,
      child: BotaoAnimado(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(13), border: Border.all(color: c.border, width: c.bw)),
          child: Icon(ic, size: 21, color: c.text),
        ),
      ),
    );
  }

  // ───────────────────── DESTAQUE: CAIXA + LUCRO ─────────────────────
  Widget _hero(HotelColors c, _Resumo r, List<TransacaoFinanceira> l) {
    final negativo = r.caixa < 0;
    final base = negativo ? c.red : c.brand;
    final escuro = Color.lerp(base, Colors.black, 0.35)!;
    final fg = textoSobre(Color.lerp(base, escuro, 0.5)!);
    final serie = _serieCaixa(l, 30).valores;
    final consumo = r.entMes > 0 ? (r.saiMes / r.entMes).clamp(0.0, 1.0) : (r.saiMes > 0 ? 1.0 : 0.0);
    final lucroNeg = r.lucroMes < 0;

    return Semantics(
      container: true,
      label: 'Caixa acumulado ${_v(r.caixa)}. Lucro do mês ${_v(r.lucroMes)}.',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [base, escuro]),
          boxShadow: c.hc ? const [] : [BoxShadow(color: base.withValues(alpha: 0.35), blurRadius: 28, offset: const Offset(0, 12))],
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('CAIXA ACUMULADO', style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
                  const Spacer(),
                  if (r.primeira != null) Text('desde ${_dm(r.primeira!)}/${r.primeira!.year}', style: TextStyle(color: fg.withValues(alpha: 0.7), fontSize: 12)),
                ],
              ),
              const SizedBox(height: 6),
              _Contagem(
                valor: r.caixa,
                formato: (v) => _ocultar ? 'R\$ ••••••' : moeda(v),
                estilo: TextStyle(color: fg, fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: -1.2, height: 1.05),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 54,
                child: AnimatedBuilder(
                  animation: _prog,
                  builder: (_, __) => CustomPaint(
                    size: const Size(double.infinity, 54),
                    painter: _SparkPainter(valores: serie, cor: fg, progresso: _prog.value),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Lucro do mês, embaixo
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: fg.withValues(alpha: 0.22)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('LUCRO DO MÊS', style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
                        const Spacer(),
                        _chipVariacao(r.variacaoLucro, fg),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _Contagem(
                      valor: r.lucroMes,
                      formato: (v) => _ocultar ? 'R\$ ••••' : moeda(v),
                      estilo: TextStyle(color: fg, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: Stack(
                        children: [
                          Container(height: 8, color: fg.withValues(alpha: 0.18)),
                          AnimatedBuilder(
                            animation: _prog,
                            builder: (_, __) => FractionallySizedBox(
                              widthFactor: (consumo * _prog.value).clamp(0.0, 1.0),
                              child: Container(height: 8, color: lucroNeg ? const Color(0xFFFFB4B4) : fg),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      r.entMes == 0
                          ? 'Sem entradas neste mês ainda.'
                          : 'Os gastos consomem ${_pct(r.saiMes / r.entMes * 100)} das entradas (${_v(r.entMes)}).',
                      style: TextStyle(color: fg.withValues(alpha: 0.85), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipVariacao(double? v, Color fg) {
    if (v == null) {
      return Text('sem comparação', style: TextStyle(color: fg.withValues(alpha: 0.7), fontSize: 11.5));
    }
    final sobe = v >= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: fg.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(sobe ? Icons.trending_up_rounded : Icons.trending_down_rounded, size: 15, color: fg),
          const SizedBox(width: 4),
          Text('${sobe ? '+' : '−'}${_pct(v.abs())} vs mês passado', style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  // ───────────────────── MÉTRICAS ─────────────────────
  Widget _kpis(HotelColors c, _Resumo r) {
    final agora = DateTime.now();
    final diasNoMes = DateTime(agora.year, agora.month + 1, 0).day;
    final decorridos = agora.day;
    final totalQ = globalGerenciador.listaQuartos.length;
    final ocupados = globalGerenciador.listaQuartos.where((q) => q.status == 'Ocupado').length;
    final ticket = r.estadiasMes > 0 ? r.entMes / r.estadiasMes : 0.0;
    final mediaDia = r.entMes / math.max(1, decorridos);
    final projecao = decorridos >= 3 ? r.lucroMes / decorridos * diasNoMes : null;
    final margem = r.entMes > 0 ? r.lucroMes / r.entMes * 100 : null;

    final itens = <_KpiDado>[
      _KpiDado('📥', 'Entradas do mês', r.entMes, (v) => _v(v), c.green, variacao: r.variacao(r.entMes, r.entAnt)),
      _KpiDado('📤', 'Gastos do mês', r.saiMes, (v) => _v(v), c.red, variacao: r.variacao(r.saiMes, r.saiAnt), subirEhBom: false),
      _KpiDado('🧾', 'Ticket médio', ticket, (v) => _v(v), c.brand, sub: '${r.estadiasMes} estadia${r.estadiasMes == 1 ? '' : 's'} no mês'),
      _KpiDado('📆', 'Média por dia', mediaDia, (v) => _v(v), c.brand, sub: 'de entradas, no mês'),
      _KpiDado('🔮', 'Projeção do lucro', projecao ?? 0, (v) => projecao == null ? '—' : _v(v), projecao != null && projecao < 0 ? c.red : c.green, sub: projecao == null ? 'precisa de 3 dias de dados' : 'até o fim do mês'),
      _KpiDado('📊', 'Margem de lucro', margem ?? 0, (v) => margem == null ? '—' : _pct(v), (margem ?? 0) < 0 ? c.red : c.green, sub: 'lucro sobre entradas'),
      _KpiDado('🛏️', 'Ocupação agora', totalQ == 0 ? 0 : ocupados / totalQ * 100, (v) => totalQ == 0 ? '—' : _pct(v), c.brand, sub: '$ocupados de $totalQ quartos'),
      _KpiDado('🏷️', 'Maior gasto', r.maiorGasto, (v) => r.maiorGasto == 0 ? '—' : _v(v), c.red, sub: r.maiorGasto == 0 ? 'nenhum no mês' : r.maiorGastoDesc),
    ];

    return LayoutBuilder(
      builder: (context, box) {
        final colunas = box.maxWidth >= 620 ? 4 : 2;
        final larg = (box.maxWidth - 10 * (colunas - 1)) / colunas;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (var i = 0; i < itens.length; i++) SizedBox(width: larg, child: _kpiCard(c, itens[i], i))],
        );
      },
    );
  }

  Widget _kpiCard(HotelColors c, _KpiDado k, int i) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + i * 70),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Opacity(opacity: t.clamp(0.0, 1.0), child: Transform.scale(scale: 0.92 + 0.08 * t, child: child)),
      child: HCard(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: k.cor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
                  child: Emo(k.glifo, tamanho: 16),
                ),
                const Spacer(),
                if (k.variacao != null) _miniVariacao(c, k),
              ],
            ),
            const SizedBox(height: 10),
            Text(k.rotulo, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: _Contagem(valor: k.valor, formato: k.formato, estilo: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: c.text, letterSpacing: -0.3)),
            ),
            if (k.sub != null) ...[
              const SizedBox(height: 2),
              Text(k.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: c.text3)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _miniVariacao(HotelColors c, _KpiDado k) {
    final v = k.variacao!;
    final bom = k.subirEhBom ? v >= 0 : v <= 0;
    final cor = bom ? c.green : c.red;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(color: cor.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
      child: Text('${v >= 0 ? '▲' : '▼'} ${_pct(v.abs())}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: cor)),
    );
  }

  // ───────────────────── CARTÃO PADRÃO ─────────────────────
  Widget _secao(HotelColors c, String titulo, String sub, Widget corpo, {Widget? topo}) {
    return HCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
          const SizedBox(height: 2),
          Text(sub, style: TextStyle(fontSize: 12.5, color: c.text2)),
          if (topo != null) ...[const SizedBox(height: 12), topo],
          const SizedBox(height: 14),
          corpo,
        ],
      ),
    );
  }

  // ───────────────────── GRÁFICO: ENTRADAS × GASTOS ─────────────────────
  Widget _cardBarras(HotelColors c, _Resumo r) {
    final sel = _mesSel.clamp(0, 5);
    final e = r.entMeses[sel], s = r.saiMeses[sel], lucro = e - s;
    final rotulos = [for (final m in r.meses) _mesesCurto[m.month - 1]];

    return _secao(
      c,
      'Entradas × gastos',
      'Últimos 6 meses. Toque em um mês para ver os detalhes.',
      Column(
        children: [
          LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                HapticFeedback.selectionClick();
                setState(() => _mesSel = (d.localPosition.dx / (box.maxWidth / 6)).floor().clamp(0, 5));
              },
              child: Semantics(
                label: 'Gráfico de barras de entradas e gastos dos últimos 6 meses. Mês selecionado: ${rotulos[sel]}, entradas ${_v(e)}, gastos ${_v(s)}.',
                child: AnimatedBuilder(
                  animation: _prog,
                  builder: (_, __) => CustomPaint(
                    size: Size(box.maxWidth, 200),
                    painter: _BarrasPainter(
                      ent: r.entMeses,
                      sai: r.saiMeses,
                      rotulos: rotulos,
                      sel: sel,
                      progresso: _prog.value,
                      corEnt: c.green,
                      corSai: c.red,
                      corGrade: c.border,
                      corTexto: c.text3,
                      corTextoSel: c.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Container(
              key: ValueKey(sel),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.border, width: c.bw)),
              child: Row(
                children: [
                  _miniNumero(c, 'Entradas', _v(e), c.green),
                  _miniNumero(c, 'Gastos', _v(s), c.red),
                  _miniNumero(c, lucro >= 0 ? 'Lucro' : 'Prejuízo', _v(lucro.abs()), lucro >= 0 ? c.brandDark : c.red),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [_legenda(c, c.green, 'Entradas'), const SizedBox(width: 16), _legenda(c, c.red, 'Gastos')],
          ),
        ],
      ),
    );
  }

  Widget _miniNumero(HotelColors c, String rotulo, String valor, Color cor) {
    return Expanded(
      child: Column(
        children: [
          Text(rotulo, style: TextStyle(fontSize: 11.5, color: c.text2)),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: Text(valor, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: cor))),
        ],
      ),
    );
  }

  Widget _legenda(HotelColors c, Color cor, String t) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(t, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w600)),
        ],
      );

  // ───────────────────── GRÁFICO: EVOLUÇÃO DO CAIXA ─────────────────────
  Widget _cardLinha(HotelColors c, List<TransacaoFinanceira> l) {
    final n = _dias[_periodo];
    final serie = _serieCaixa(l, n);
    final idx = (_pontoSel ?? serie.valores.length - 1).clamp(0, serie.valores.length - 1);
    final inicio = serie.valores.first;
    final fim = serie.valores.last;
    final dif = fim - inicio;

    return _secao(
      c,
      'Evolução do caixa',
      'Arraste o dedo no gráfico para ver o saldo de cada dia.',
      topo: FiltroChips(
        opcoes: const ['7 dias', '30 dias', '90 dias'],
        selecionado: _periodo,
        onChanged: (i) {
          setState(() {
            _periodo = i;
            _pontoSel = null;
          });
          _reanimar();
        },
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_dm(serie.dias[idx]), style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w700)),
                    Text(_v(serie.valores[idx]), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c.text, letterSpacing: -0.4)),
                  ],
                ),
              ),
              Selo(
                texto: '${dif >= 0 ? '+' : '−'}${_v(dif.abs())} no período',
                cor: dif >= 0 ? c.green : c.red,
                fundo: dif >= 0 ? c.greenSoft : c.redSoft,
              ),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) {
              void escolher(Offset p) {
                final i = (p.dx / box.maxWidth * (serie.valores.length - 1)).round().clamp(0, serie.valores.length - 1);
                if (i != _pontoSel) {
                  HapticFeedback.selectionClick();
                  setState(() => _pontoSel = i);
                }
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => escolher(d.localPosition),
                onHorizontalDragStart: (d) => escolher(d.localPosition),
                onHorizontalDragUpdate: (d) => escolher(d.localPosition),
                child: Semantics(
                  label: 'Gráfico da evolução do caixa nos últimos $n dias. De ${_v(inicio)} para ${_v(fim)}.',
                  child: AnimatedBuilder(
                    animation: _prog,
                    builder: (_, __) => CustomPaint(
                      size: Size(box.maxWidth, 190),
                      painter: _LinhaPainter(
                        valores: serie.valores,
                        progresso: _prog.value,
                        sel: idx,
                        cor: c.brand,
                        corGrade: c.border,
                        corTexto: c.text3,
                        corFundo: c.surface,
                        rotuloIni: _dm(serie.dias.first),
                        rotuloFim: _dm(serie.dias.last),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ───────────────────── GRÁFICO: PARA ONDE VAI O DINHEIRO ─────────────────────
  Widget _cardDonut(HotelColors c, List<TransacaoFinanceira> l) {
    final agora = DateTime.now();
    final grupos = <String, double>{};
    final nomes = <String, String>{};
    for (final t in l) {
      if (t.tipo != 'Saída' || t.data.month != agora.month || t.data.year != agora.year) continue;
      final k = t.descricao.trim().toLowerCase();
      grupos[k] = (grupos[k] ?? 0) + t.valor;
      nomes.putIfAbsent(k, () => t.descricao.trim());
    }
    final ord = grupos.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final fatias = <MapEntry<String, double>>[];
    var outros = 0.0;
    for (var i = 0; i < ord.length; i++) {
      if (i < 5) {
        fatias.add(MapEntry(nomes[ord[i].key]!, ord[i].value));
      } else {
        outros += ord[i].value;
      }
    }
    if (outros > 0) fatias.add(MapEntry('Outros', outros));
    final total = fatias.fold<double>(0, (s, e) => s + e.value);
    final paleta = [c.brand, c.green, kAmarelo, c.red, const Color(0xFF8B5CF6), const Color(0xFF14B8A6)];
    final sel = _fatiaSel != null && _fatiaSel! < fatias.length ? _fatiaSel : null;

    return _secao(
      c,
      'Para onde vai o dinheiro',
      'Gastos do mês agrupados por descrição.',
      total == 0
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Center(child: Text('Nenhum gasto registrado neste mês.', style: TextStyle(color: c.text2, fontSize: 13))),
            )
          : LayoutBuilder(
              builder: (context, box) {
                final largo = box.maxWidth >= 480;
                final tam = largo ? 190.0 : math.min(box.maxWidth, 210.0);
                final rosca = GestureDetector(
                  onTapDown: (d) {
                    final centro = Offset(tam / 2, tam / 2);
                    final v = d.localPosition - centro;
                    if (v.distance < tam * 0.22 || v.distance > tam / 2 + 8) {
                      setState(() => _fatiaSel = null);
                      return;
                    }
                    var ang = math.atan2(v.dy, v.dx) + math.pi / 2;
                    if (ang < 0) ang += 2 * math.pi;
                    var acum = 0.0;
                    for (var i = 0; i < fatias.length; i++) {
                      acum += fatias[i].value / total * 2 * math.pi;
                      if (ang <= acum) {
                        HapticFeedback.selectionClick();
                        setState(() => _fatiaSel = i);
                        return;
                      }
                    }
                  },
                  child: SizedBox(
                    width: tam,
                    height: tam,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: _prog,
                          builder: (_, __) => CustomPaint(
                            size: Size(tam, tam),
                            painter: _DonutPainter(valores: [for (final f in fatias) f.value], cores: [for (var i = 0; i < fatias.length; i++) paleta[i % paleta.length]], sel: sel, progresso: _prog.value, fundo: c.border),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(sel == null ? 'Total' : fatias[sel].key, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w700)),
                            SizedBox(
                              width: tam * 0.5,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(_v(sel == null ? total : fatias[sel].value), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.text)),
                              ),
                            ),
                            if (sel != null) Text(_pct(fatias[sel].value / total * 100), style: TextStyle(fontSize: 12, color: c.text3, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                  ),
                );

                final legenda = Column(
                  children: [
                    for (var i = 0; i < fatias.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: BotaoAnimado(
                          onTap: () => setState(() => _fatiaSel = _fatiaSel == i ? null : i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: sel == i ? paleta[i % paleta.length].withValues(alpha: 0.14) : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Container(width: 11, height: 11, decoration: BoxDecoration(color: paleta[i % paleta.length], borderRadius: BorderRadius.circular(4))),
                                const SizedBox(width: 10),
                                Expanded(child: Text(fatias[i].key, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: c.text, fontWeight: FontWeight.w600))),
                                Text(_pct(fatias[i].value / total * 100), style: TextStyle(fontSize: 13, color: c.text2, fontWeight: FontWeight.w800)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );

                return largo
                    ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [rosca, const SizedBox(width: 16), Expanded(child: legenda)])
                    : Column(children: [Center(child: rosca), const SizedBox(height: 8), legenda]);
              },
            ),
    );
  }

  // ───────────────────── GRÁFICO: DIAS DA SEMANA ─────────────────────
  Widget _cardSemana(HotelColors c, List<TransacaoFinanceira> l) {
    final hoje = soDia(DateTime.now());
    final corte = DateTime(hoje.year, hoje.month, hoje.day - 89);
    final soma = List<double>.filled(7, 0);
    for (final t in l) {
      if (t.tipo != 'Entrada' || soDia(t.data).isBefore(corte)) continue;
      soma[t.data.weekday - 1] += t.valor;
    }
    final maxV = soma.reduce(math.max);
    final melhor = maxV > 0 ? soma.indexOf(maxV) : -1;

    return _secao(
      c,
      'Dias que mais faturam',
      'Entradas dos últimos 90 dias por dia da semana.',
      maxV == 0
          ? Center(child: Text('Ainda sem entradas nesse período.', style: TextStyle(color: c.text2, fontSize: 13)))
          : Column(
              children: [
                for (var i = 0; i < 7; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        SizedBox(width: 36, child: Text(_diasSemanaCurto[i], style: TextStyle(fontSize: 13, fontWeight: i == melhor ? FontWeight.w800 : FontWeight.w600, color: i == melhor ? c.text : c.text2))),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (_, box) => TweenAnimationBuilder<double>(
                              key: ValueKey('semana$i${soma[i]}'),
                              tween: Tween(begin: 0, end: soma[i] / maxV),
                              duration: Duration(milliseconds: 600 + i * 80),
                              curve: Curves.easeOutCubic,
                              builder: (_, v, __) => Stack(
                                children: [
                                  Container(height: 14, decoration: BoxDecoration(color: c.border.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(99))),
                                  Container(
                                    height: 14,
                                    width: math.max(v > 0 ? 8.0 : 0.0, box.maxWidth * v),
                                    decoration: BoxDecoration(color: i == melhor ? c.green : c.brand.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(99)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 86,
                          child: Text(_v(soma[i]), textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.text)),
                        ),
                      ],
                    ),
                  ),
                if (melhor >= 0) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Emo('🏆', tamanho: 16),
                      const SizedBox(width: 8),
                      Expanded(child: Text('${_diasSemanaCurto[melhor]} é o seu melhor dia: ${_v(soma[melhor])} em 90 dias.', style: TextStyle(fontSize: 12.5, color: c.text2))),
                    ],
                  ),
                ],
              ],
            ),
    );
  }

  // ───────────────────── MOVIMENTAÇÕES ─────────────────────
  Widget _cardLista(HotelColors c, List<TransacaoFinanceira> todas) {
    final ord = [...todas]..sort((a, b) => b.data.compareTo(a.data));
    final filtradas = ord.where((t) => _filtroLista == 0 || (_filtroLista == 1 && t.tipo == 'Entrada') || (_filtroLista == 2 && t.tipo == 'Saída')).toList();
    final mostrar = filtradas.take(_verMais ? 60 : 8).toList();

    return _secao(
      c,
      'Movimentações',
      '${filtradas.length} registro(s)',
      topo: FiltroChips(
        opcoes: const ['Todas', 'Entradas', 'Gastos'],
        selecionado: _filtroLista,
        onChanged: (i) => setState(() {
          _filtroLista = i;
          _verMais = false;
        }),
      ),
      filtradas.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('Nenhuma movimentação nesse filtro.', style: TextStyle(color: c.text2, fontSize: 13))))
          : Column(
              children: [
                for (var i = 0; i < mostrar.length; i++) ...[
                  _linhaMov(c, mostrar[i]),
                  if (i < mostrar.length - 1) Divider(height: 1, color: c.borderSoft),
                ],
                if (filtradas.length > 8)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextButton(
                      onPressed: () => setState(() => _verMais = !_verMais),
                      style: TextButton.styleFrom(foregroundColor: c.brandDark, minimumSize: const Size(48, 44)),
                      child: Text(_verMais ? 'Ver menos' : 'Ver mais', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _linhaMov(HotelColors c, TransacaoFinanceira t) {
    final entrada = t.tipo == 'Entrada';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          IconChip(glifo: entrada ? '📥' : '📤', bg: entrada ? c.greenSoft : c.redSoft, tamanho: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.descricao, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text)),
                Text('${_dm(t.data)} às ${_hm(t.data)}', style: TextStyle(fontSize: 12, color: c.text3)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${entrada ? '+' : '−'} ${_v(t.valor)}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: entrada ? c.green : c.red)),
        ],
      ),
    );
  }

  // ───────────────────── NOVO GASTO ─────────────────────
  void _novoGasto() {
    final c = context.c;
    final descCtrl = TextEditingController();
    final valorCtrl = TextEditingController();
    final erro = ValueNotifier<String?>(null);
    const sugestoes = ['Luz', 'Água', 'Internet', 'Limpeza', 'Manutenção', 'Compras', 'Salário', 'Lavanderia'];

    mostrarDialogo(
      context,
      titulo: 'Registrar gasto',
      conteudo: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 4),
          campo(context, descCtrl, 'Descrição *', formatadores: const [TextoCurtoFormatter(max: 40)], capitalizacao: TextCapitalization.sentences),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in sugestoes)
                BotaoAnimado(
                  onTap: () {
                    descCtrl.text = s;
                    descCtrl.selection = TextSelection.collapsed(offset: s.length);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.border, width: c.bw)),
                    child: Text(s, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.brandDark)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          campo(context, valorCtrl, 'Valor *', tipo: TextInputType.number, formatadores: const [MoedaInputFormatter()]),
          erroNoDialogo(context, erro),
        ],
      ),
      acoes: [
        botaoCancelar(context),
        BotaoSolido(
          label: 'Salvar',
          color: c.brand,
          onTap: () {
            final desc = descCtrl.text.trim();
            final valor = MoedaInputFormatter.paraValor(valorCtrl.text);
            if (desc.length < 3) {
              erro.value = 'Descreva o gasto (mínimo 3 letras).';
              return;
            }
            if (valor <= 0) {
              erro.value = 'Informe um valor maior que zero.';
              return;
            }
            globalGerenciador.adicionarGasto(desc, valor);
            Navigator.pop(context);
            setState(() {});
            _reanimar();
            aviso(context, 'Gasto de ${moeda(valor)} registrado');
          },
        ),
      ],
    );
  }
}

// =============================================================================
//  PEÇAS
// =============================================================================
class _KpiDado {
  final String glifo;
  final String rotulo;
  final double valor;
  final String Function(double) formato;
  final Color cor;
  final String? sub;
  final double? variacao;
  final bool subirEhBom;
  _KpiDado(this.glifo, this.rotulo, this.valor, this.formato, this.cor, {this.sub, this.variacao, this.subirEhBom = true});
}

class _Entra extends StatelessWidget {
  final int ordem;
  final Widget child;
  const _Entra(this.ordem, this.child);

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 450 + ordem * 80),
      curve: Curves.easeOutCubic,
      builder: (_, v, ch) => Opacity(opacity: v.clamp(0.0, 1.0), child: Transform.translate(offset: Offset(0, (1 - v) * 16), child: ch)),
      child: child,
    );
  }
}

/// Número que "conta" até o valor novo.
class _Contagem extends StatelessWidget {
  final double valor;
  final String Function(double) formato;
  final TextStyle estilo;
  const _Contagem({required this.valor, required this.formato, required this.estilo});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: valor),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, v, __) => Text(formato(v), maxLines: 1, style: estilo),
    );
  }
}

// =============================================================================
//  DESENHOS DOS GRÁFICOS
// =============================================================================
void _texto(Canvas canvas, String t, Offset pos, TextStyle estilo, {TextAlign alinhar = TextAlign.left, double larg = 100}) {
  final tp = TextPainter(text: TextSpan(text: t, style: estilo), textDirection: TextDirection.ltr, textAlign: alinhar, maxLines: 1)..layout(maxWidth: larg);
  final dx = alinhar == TextAlign.center ? pos.dx - tp.width / 2 : (alinhar == TextAlign.right ? pos.dx - tp.width : pos.dx);
  tp.paint(canvas, Offset(dx, pos.dy));
}

Path _curva(List<Offset> p) {
  final path = Path()..moveTo(p.first.dx, p.first.dy);
  for (var i = 0; i < p.length - 1; i++) {
    final meio = (p[i].dx + p[i + 1].dx) / 2;
    path.cubicTo(meio, p[i].dy, meio, p[i + 1].dy, p[i + 1].dx, p[i + 1].dy);
  }
  return path;
}

class _SparkPainter extends CustomPainter {
  final List<double> valores;
  final Color cor;
  final double progresso;
  _SparkPainter({required this.valores, required this.cor, required this.progresso});

  @override
  void paint(Canvas canvas, Size size) {
    if (valores.length < 2) return;
    final minV = valores.reduce(math.min), maxV = valores.reduce(math.max);
    final range = (maxV - minV) == 0 ? 1.0 : (maxV - minV);
    final pts = [
      for (var i = 0; i < valores.length; i++)
        Offset(i / (valores.length - 1) * size.width, 4 + (1 - (valores[i] - minV) / range) * (size.height - 8)),
    ];
    final linha = _curva(pts);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progresso, size.height));
    final fill = Path.from(linha)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [cor.withValues(alpha: 0.28), cor.withValues(alpha: 0)]).createShader(Offset.zero & size),
    );
    canvas.drawPath(linha, Paint()..color = cor..style = PaintingStyle.stroke..strokeWidth = 2.4..strokeCap = StrokeCap.round);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SparkPainter o) => o.progresso != progresso || o.valores != valores || o.cor != cor;
}

class _LinhaPainter extends CustomPainter {
  final List<double> valores;
  final double progresso;
  final int sel;
  final Color cor, corGrade, corTexto, corFundo;
  final String rotuloIni, rotuloFim;

  _LinhaPainter({
    required this.valores,
    required this.progresso,
    required this.sel,
    required this.cor,
    required this.corGrade,
    required this.corTexto,
    required this.corFundo,
    required this.rotuloIni,
    required this.rotuloFim,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const topo = 12.0, base = 24.0;
    final h = size.height - topo - base;
    final minV = valores.reduce(math.min), maxV = valores.reduce(math.max);
    final range = (maxV - minV) == 0 ? 1.0 : (maxV - minV);
    double y(double v) => topo + (1 - (v - minV) / range) * h;

    final grade = Paint()..color = corGrade.withValues(alpha: 0.6)..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final yy = topo + h * i / 3;
      canvas.drawLine(Offset(0, yy), Offset(size.width, yy), grade);
    }
    if (minV < 0 && maxV > 0) {
      canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), Paint()..color = corTexto..strokeWidth = 1.2);
    }
    final estiloTxt = TextStyle(color: corTexto, fontSize: 11, fontWeight: FontWeight.w600);
    _texto(canvas, rotuloIni, Offset(0, size.height - 16), estiloTxt);
    _texto(canvas, rotuloFim, Offset(size.width, size.height - 16), estiloTxt, alinhar: TextAlign.right);

    final pts = [
      for (var i = 0; i < valores.length; i++) Offset(i / (valores.length - 1) * size.width, y(valores[i])),
    ];
    final linha = _curva(pts);

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progresso, size.height));
    final fill = Path.from(linha)
      ..lineTo(size.width, topo + h)
      ..lineTo(0, topo + h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [cor.withValues(alpha: 0.32), cor.withValues(alpha: 0.0)]).createShader(Rect.fromLTWH(0, topo, size.width, h)),
    );
    canvas.drawPath(linha, Paint()..color = cor..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round);
    canvas.restore();

    final p = pts[sel.clamp(0, pts.length - 1)];
    if (p.dx <= size.width * progresso + 1) {
      canvas.drawLine(Offset(p.dx, topo), Offset(p.dx, topo + h), Paint()..color = cor.withValues(alpha: 0.5)..strokeWidth = 1.5);
      canvas.drawCircle(p, 8, Paint()..color = cor.withValues(alpha: 0.25));
      canvas.drawCircle(p, 5.5, Paint()..color = cor);
      canvas.drawCircle(p, 2.5, Paint()..color = corFundo);
    }
  }

  @override
  bool shouldRepaint(_LinhaPainter o) => o.progresso != progresso || o.sel != sel || o.valores != valores || o.cor != cor;
}

class _BarrasPainter extends CustomPainter {
  final List<double> ent, sai;
  final List<String> rotulos;
  final int sel;
  final double progresso;
  final Color corEnt, corSai, corGrade, corTexto, corTextoSel;

  _BarrasPainter({
    required this.ent,
    required this.sai,
    required this.rotulos,
    required this.sel,
    required this.progresso,
    required this.corEnt,
    required this.corSai,
    required this.corGrade,
    required this.corTexto,
    required this.corTextoSel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const rodape = 26.0;
    final base = size.height - rodape;
    final maxV = math.max(1.0, math.max(ent.reduce(math.max), sai.reduce(math.max)));
    final grade = Paint()..color = corGrade.withValues(alpha: 0.6)..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final yy = base - base * 0.92 * i / 3;
      canvas.drawLine(Offset(0, yy), Offset(size.width, yy), grade);
    }

    final n = ent.length;
    final w = size.width / n;
    final barra = math.min(26.0, w * 0.3);

    for (var i = 0; i < n; i++) {
      final cx = w * i + w / 2;
      final ativo = i == sel;
      if (ativo) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * i + 3, 0, w - 6, size.height), const Radius.circular(14)),
          Paint()..color = corTextoSel.withValues(alpha: 0.06),
        );
      }
      final opac = ativo ? 1.0 : 0.6;
      void desenha(double v, double dx, Color cor) {
        final hh = base * 0.92 * (v / maxV) * progresso;
        if (hh <= 0) return;
        canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(cx + dx, base - hh, barra, hh), topLeft: const Radius.circular(8), topRight: const Radius.circular(8)),
          Paint()..color = cor.withValues(alpha: opac),
        );
      }

      desenha(ent[i], -barra - 2, corEnt);
      desenha(sai[i], 2, corSai);
      _texto(
        canvas,
        rotulos[i],
        Offset(cx, size.height - 18),
        TextStyle(color: ativo ? corTextoSel : corTexto, fontSize: 12, fontWeight: ativo ? FontWeight.w800 : FontWeight.w600),
        alinhar: TextAlign.center,
        larg: w,
      );
    }
  }

  @override
  bool shouldRepaint(_BarrasPainter o) => o.progresso != progresso || o.sel != sel || o.ent != ent || o.sai != sai;
}

class _DonutPainter extends CustomPainter {
  final List<double> valores;
  final List<Color> cores;
  final int? sel;
  final double progresso;
  final Color fundo;

  _DonutPainter({required this.valores, required this.cores, required this.sel, required this.progresso, required this.fundo});

  @override
  void paint(Canvas canvas, Size size) {
    final total = valores.fold<double>(0, (s, v) => s + v);
    if (total <= 0) return;
    const traco = 26.0;
    final raio = math.min(size.width, size.height) / 2 - traco / 2 - 8;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: raio);

    canvas.drawArc(rect, 0, 2 * math.pi, false, Paint()..color = fundo.withValues(alpha: 0.35)..style = PaintingStyle.stroke..strokeWidth = traco);

    var inicio = -math.pi / 2;
    final folga = valores.length > 1 ? 0.04 : 0.0;
    for (var i = 0; i < valores.length; i++) {
      final fatia = valores[i] / total * 2 * math.pi * progresso;
      final ativo = sel == i;
      final p = Paint()
        ..color = cores[i].withValues(alpha: sel == null || ativo ? 1 : 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = ativo ? traco + 8 : traco
        ..strokeCap = StrokeCap.butt;
      final varre = math.max(0.0, fatia - folga);
      if (varre > 0) canvas.drawArc(rect, inicio + folga / 2, varre, false, p);
      inicio += fatia;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter o) => o.progresso != progresso || o.sel != sel || o.valores != valores;
}