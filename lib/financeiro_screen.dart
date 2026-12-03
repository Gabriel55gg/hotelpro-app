import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'assistente_sheet.dart';
import 'formatadores.dart';
import 'inicio_screen.dart' show globalNomePousada;
import 'main.dart';
import 'models/reserva.dart' show soDia;

// =============================================================================
//  FINANCEIRO
//  - Escolha qualquer mês (setas, calendário de meses, gráfico ou deslizando o cartão)
//  - Destaque: caixa acumulado + lucro do mês
//  - 8 métricas clicáveis, 4 gráficos animados e interativos
//  - Aurora (IA) com dicas que trocam ao tocar, perguntas prontas e relatório
//  - Movimentações por dia com busca, filtros e detalhes
// =============================================================================

const _mesesNome = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
const _mesesAbrev = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];
const _diasSemanaCurto = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];
const _diasSemanaLongo = ['segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado', 'domingo'];

const _catsGasto = <(String, String)>[
  ('🧹', 'Limpeza'),
  ('🔧', 'Manutenção'),
  ('💡', 'Contas'),
  ('👷', 'Equipe'),
  ('📦', 'Outros'),
];

const _palavras = <String, List<String>>{
  'Limpeza': ['limp', 'sabao', 'sabão', 'detergente', 'lavanderia', 'toalha', 'lencol', 'lençol', 'cloro'],
  'Manutenção': ['manut', 'conserto', 'reparo', 'pintura', 'encanador', 'eletric', 'obra', 'ar condicionado'],
  'Contas': ['luz', 'energia', 'água', 'agua', 'internet', 'telefone', 'aluguel', 'imposto', 'taxa', 'gás', 'gas', 'conta'],
  'Equipe': ['salário', 'salario', 'funcion', 'diarista', 'camareira', 'pagamento', 'equipe', 'comiss'],
};

String _emojiCat(String nome) {
  for (final c in _catsGasto) {
    if (c.$2 == nome) return c.$1;
  }
  return nome == 'Hospedagem' ? '🛏️' : '📦';
}

class _Mov {
  final bool entrada;
  final String desc;
  final String cat;
  final DateTime data;
  final double valor;
  _Mov(this.entrada, this.desc, this.cat, this.data, this.valor);
}

List<_Mov> _carregarMovs() {
  final lista = globalGerenciador.historicoCaixa.map((t) {
    final entrada = t.tipo == 'Entrada';
    var desc = t.descricao.toString();
    var cat = entrada ? 'Hospedagem' : 'Outros';
    if (!entrada) {
      var achou = false;
      for (final c in _catsGasto) {
        if (desc == c.$2) {
          cat = c.$2;
          achou = true;
          break;
        }
        if (desc.startsWith('${c.$2} · ')) {
          cat = c.$2;
          desc = desc.substring(c.$2.length + 3);
          achou = true;
          break;
        }
      }
      if (!achou) {
        final low = desc.toLowerCase();
        for (final e in _palavras.entries) {
          if (e.value.any(low.contains)) {
            cat = e.key;
            break;
          }
        }
      }
    }
    return _Mov(entrada, desc, cat, t.data, t.valor.toDouble());
  }).toList();
  lista.sort((a, b) => b.data.compareTo(a.data));
  return lista;
}

DateTime _addMes(DateTime m, int d) => DateTime(m.year, m.month + d);
bool _mesmoMes(DateTime a, DateTime b) => a.year == b.year && a.month == b.month;
DateTime _fimMes(DateTime m) => DateTime(m.year, m.month + 1, 0);
double _soma(List<_Mov> l, DateTime m, bool entrada) =>
    l.where((e) => e.entrada == entrada && _mesmoMes(e.data, m)).fold(0.0, (a, e) => a + e.valor);

String _nomeMes(DateTime m) => '${_mesesNome[m.month - 1][0].toUpperCase()}${_mesesNome[m.month - 1].substring(1)} ${m.year}';
String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String _dm(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
String _pct(double v) => '${v.toStringAsFixed(v.abs() >= 10 ? 0 : 1).replaceAll('.', ',')}%';
double? _variacao(double atual, double ant) => ant == 0 ? null : (atual - ant) / ant.abs() * 100;

String _rotuloDia(DateTime d) {
  final h = DateTime.now();
  final hoje = DateTime(h.year, h.month, h.day);
  final dia = DateTime(d.year, d.month, d.day);
  final diff = hoje.difference(dia).inDays;
  if (diff == 0) return 'HOJE';
  if (diff == 1) return 'ONTEM';
  return dataBr(d);
}

/// Caixa acumulado ao fim de cada dia, de [ini] até [fim].
({List<double> valores, List<DateTime> dias}) _serie(List<_Mov> l, DateTime ini, DateTime fim) {
  final i0 = soDia(ini), f0 = soDia(fim);
  final n = DateTime.utc(f0.year, f0.month, f0.day).difference(DateTime.utc(i0.year, i0.month, i0.day)).inDays + 1;
  var acum = 0.0;
  final delta = List<double>.filled(n, 0);
  for (final m in l) {
    final d = soDia(m.data);
    final s = m.entrada ? m.valor : -m.valor;
    if (d.isBefore(i0)) {
      acum += s;
    } else {
      final i = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(i0.year, i0.month, i0.day)).inDays;
      if (i >= 0 && i < n) delta[i] += s;
    }
  }
  final valores = <double>[];
  final dias = <DateTime>[];
  for (var i = 0; i < n; i++) {
    acum += delta[i];
    valores.add(acum);
    dias.add(DateTime(i0.year, i0.month, i0.day + i));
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

  late DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  int _filtro = 0; // 0 tudo, 1 entradas, 2 gastos
  String _busca = '';
  String? _catFiltro;
  bool _oculto = false;
  int _periodo = 1; // 0 = 7 dias, 1 = 30 dias, 2 = 90 dias, 3 = o mês inteiro
  int? _pontoSel;
  int? _diaSel;
  int _dica = 0;
  bool _verMais = false;

  static const _periodos = [7, 30, 90];

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  String _v(double v) => _oculto ? 'R\$ ••••' : moeda(v);

  bool get _ehMesAtual => !_mes.isBefore(DateTime(DateTime.now().year, DateTime.now().month));

  void _reanimar() => _anim.forward(from: 0);

  /// Troca o mês exibido em toda a tela.
  void _irMes(DateTime m) {
    final agora = DateTime(DateTime.now().year, DateTime.now().month);
    final alvo = DateTime(m.year, m.month);
    if (alvo.isAfter(agora)) {
      HapticFeedback.lightImpact();
      return;
    }
    if (_mesmoMes(alvo, _mes)) return;
    HapticFeedback.selectionClick();
    setState(() {
      _mes = alvo;
      _pontoSel = null;
      _diaSel = null;
      _catFiltro = null;
      _dica = 0;
      _verMais = false;
    });
    _reanimar();
  }

  // ───────────────────── BUILD ─────────────────────
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final todos = _carregarMovs();
    final doMes = todos.where((m) => _mesmoMes(m.data, _mes)).toList();
    final ent = _soma(todos, _mes, true);
    final sai = _soma(todos, _mes, false);
    final lucro = ent - sai;
    final ant = _addMes(_mes, -1);
    final entAnt = _soma(todos, ant, true);
    final saiAnt = _soma(todos, ant, false);

    final hoje = soDia(DateTime.now());
    final ref = _ehMesAtual ? hoje : _fimMes(_mes);
    final limite = DateTime(ref.year, ref.month, ref.day + 1);
    final caixa = todos.where((m) => m.data.isBefore(limite)).fold<double>(0, (s, m) => s + (m.entrada ? m.valor : -m.valor));

    final lista = doMes.where((m) {
      if (_filtro == 1 && !m.entrada) return false;
      if (_filtro == 2 && m.entrada) return false;
      if (_catFiltro != null && m.cat != _catFiltro) return false;
      if (_busca.isNotEmpty && !m.desc.toLowerCase().contains(_busca.toLowerCase()) && !m.cat.toLowerCase().contains(_busca.toLowerCase())) return false;
      return true;
    }).toList();

    final itens = <Object>[];
    String? ultimo;
    var cont = 0;
    for (final m in lista) {
      if (!_verMais && cont >= 12) break;
      final k = dataBr(m.data);
      if (k != ultimo) {
        itens.add(_rotuloDia(m.data));
        ultimo = k;
      }
      itens.add(m);
      cont++;
    }

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Entra(0, _cabecalho(c)),
                      const SizedBox(height: 14),
                      _Entra(0, _seletorMes(c)),
                      const SizedBox(height: 12),
                      _Entra(1, _hero(c, todos, ref, caixa, ent, sai, lucro, entAnt - saiAnt)),
                      const SizedBox(height: 12),
                      if (todos.isEmpty)
                        _Entra(2, HCard(child: estadoVazio(context, '💰', 'Nada no caixa ainda', 'Quando você fizer um check-out ou registrar um gasto, tudo aparece aqui com gráficos.')))
                      else ...[
                        _Entra(2, _kpis(c, doMes, ent, sai, lucro, entAnt, saiAnt)),
                        const SizedBox(height: 12),
                        _Entra(3, _cardBarras(c, todos)),
                        const SizedBox(height: 12),
                        _Entra(4, _cardLinha(c, todos, ref)),
                        const SizedBox(height: 12),
                        _Entra(5, _cardCategorias(c, doMes, sai)),
                        const SizedBox(height: 12),
                        _Entra(6, _cardSemana(c, doMes)),
                        const SizedBox(height: 12),
                        _Entra(7, _aurora(c, doMes, ent, sai, lucro, entAnt - saiAnt)),
                      ],
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(child: Text('Movimentações', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: -0.3, color: c.text))),
                          Text('${lista.length} em ${_mesesAbrev[_mes.month - 1]}', style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _campoBusca(c),
                      const SizedBox(height: 10),
                      FiltroChips(opcoes: const ['Tudo', 'Entradas', 'Gastos'], selecionado: _filtro, onChanged: (i) => setState(() => _filtro = i)),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        alignment: Alignment.topLeft,
                        child: _catFiltro == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: BotaoAnimado(
                                    onTap: () => setState(() => _catFiltro = null),
                                    child: Selo(texto: '${_emojiCat(_catFiltro!)} $_catFiltro  ✕', cor: c.brandDark, fundo: c.brandSoft),
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
              if (itens.isEmpty)
                SliverToBoxAdapter(child: SizedBox(height: 220, child: estadoVazio(context, '🧾', 'Nenhuma movimentação', 'Nada por aqui neste mês ou filtro.')))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (ctx, i) {
                        final it = itens[i];
                        if (it is String) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 12, bottom: 8, left: 4),
                            child: Text(it, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: c.text3)),
                          );
                        }
                        return _tile(ctx, it as _Mov);
                      },
                      childCount: itens.length,
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  child: lista.length > 12
                      ? Center(
                          child: TextButton(
                            onPressed: () => setState(() => _verMais = !_verMais),
                            style: TextButton.styleFrom(foregroundColor: c.brandDark, minimumSize: const Size(48, 44)),
                            child: Text(_verMais ? 'Ver menos' : 'Ver todas (${lista.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        )
                      : const SizedBox(height: 4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────── CABEÇALHO ─────────────────────
  Widget _iconBtn(HotelColors c, IconData ic, String rotulo, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: rotulo,
      child: BotaoAnimado(
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle, border: Border.all(color: c.border, width: c.bw)),
          child: Icon(ic, size: 20, color: c.text2),
        ),
      ),
    );
  }

  Widget _cabecalho(HotelColors c) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Financeiro', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: c.text)),
              Text('Seu caixa em tempo real', style: TextStyle(fontSize: 13, color: c.text2)),
            ],
          ),
        ),
        _iconBtn(c, _oculto ? Icons.visibility_off_rounded : Icons.visibility_rounded, _oculto ? 'Mostrar valores' : 'Ocultar valores', () {
          HapticFeedback.selectionClick();
          setState(() => _oculto = !_oculto);
        }),
        const SizedBox(width: 8),
        BotaoSolido(label: 'Novo gasto', glifo: '−', color: c.red, onTap: _novoGasto),
      ],
    );
  }

  // ───────────────────── ESCOLHER O MÊS ─────────────────────
  Widget _seletorMes(HotelColors c) {
    final agora = DateTime(DateTime.now().year, DateTime.now().month);
    Widget seta(IconData ic, String rotulo, bool ativo, VoidCallback onTap) => Semantics(
          button: true,
          label: rotulo,
          child: BotaoAnimado(
            onTap: ativo ? onTap : () => HapticFeedback.lightImpact(),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(ic, size: 24, color: ativo ? c.text : c.text3.withValues(alpha: 0.4)),
            ),
          ),
        );
    return Column(
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.border, width: c.bw)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                seta(Icons.chevron_left_rounded, 'Mês anterior', true, () => _irMes(_addMes(_mes, -1))),
                BotaoAnimado(
                  onTap: _escolherMes,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.calendar_month_rounded, size: 18, color: c.brandDark),
                        const SizedBox(width: 6),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          transitionBuilder: (ch, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.4), end: Offset.zero).animate(a), child: ch)),
                          child: Text(_nomeMes(_mes), key: ValueKey(_mes), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.text)),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.expand_more_rounded, size: 18, color: c.text2),
                      ],
                    ),
                  ),
                ),
                seta(Icons.chevron_right_rounded, 'Próximo mês', !_ehMesAtual, () => _irMes(_addMes(_mes, 1))),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: _ehMesAtual
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: BotaoAnimado(
                    onTap: () => _irMes(agora),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.brand.withValues(alpha: 0.6), width: c.bw)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.today_rounded, size: 16, color: c.brandDark),
                          const SizedBox(width: 6),
                          Text('Voltar para o mês atual', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.brandDark)),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  BoxDecoration _decoSheet(HotelColors c) => BoxDecoration(
        color: c.bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: c.border, width: c.bw),
      );

  /// Janela com o ano no topo e os 12 meses em grade. Meses futuros ficam bloqueados.
  void _escolherMes() {
    final agora = DateTime(DateTime.now().year, DateTime.now().month);
    final todos = _carregarMovs();
    var ano = _mes.year;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 460),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setS) {
          final c = ctx.c;
          Widget setaAno(IconData ic, String rotulo, bool ativo, VoidCallback onTap) => Semantics(
                button: true,
                label: rotulo,
                child: BotaoAnimado(
                  onTap: ativo ? onTap : () {},
                  child: Padding(padding: const EdgeInsets.all(8), child: Icon(ic, size: 24, color: ativo ? c.text : c.text3.withValues(alpha: 0.4))),
                ),
              );
          return Container(
            decoration: _decoSheet(c),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 44, height: 5, decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99))),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      setaAno(Icons.chevron_left_rounded, 'Ano anterior', ano > 2020, () => setS(() => ano--)),
                      Expanded(child: Text('$ano', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text))),
                      setaAno(Icons.chevron_right_rounded, 'Próximo ano', ano < agora.year, () => setS(() => ano++)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Toque no mês que quer ver. O ponto mostra onde há movimentação.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: c.text3)),
                  const SizedBox(height: 12),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 2.0,
                    children: List.generate(12, (i) {
                      final m = DateTime(ano, i + 1);
                      final futuro = m.isAfter(agora);
                      final sel = _mesmoMes(m, _mes);
                      final atual = _mesmoMes(m, agora);
                      final tem = todos.any((e) => _mesmoMes(e.data, m));
                      final nome = _mesesNome[i][0].toUpperCase() + _mesesNome[i].substring(1, 3);
                      return BotaoAnimado(
                        onTap: futuro
                            ? () => HapticFeedback.lightImpact()
                            : () {
                                _irMes(m);
                                Navigator.pop(ctx);
                              },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: sel ? c.brand : c.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: sel ? c.brand : (atual ? c.brand : c.border), width: atual ? 2 : c.bw),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(nome, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: futuro ? c.text3.withValues(alpha: 0.4) : (sel ? c.onBrand : c.text))),
                              const SizedBox(height: 3),
                              Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: tem && !futuro ? (sel ? c.onBrand : c.green) : Colors.transparent)),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                  if (!_ehMesAtual) ...[
                    const SizedBox(height: 14),
                    BotaoAnimado(
                      onTap: () {
                        _irMes(agora);
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.brand.withValues(alpha: 0.6), width: c.bw)),
                        child: Text('Ir para o mês atual', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.brandDark)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        });
      },
    );
  }

  // ───────────────────── DESTAQUE: CAIXA + LUCRO ─────────────────────
  Widget _hero(HotelColors c, List<_Mov> todos, DateTime ref, double caixa, double ent, double sai, double lucro, double lucroAnt) {
    final negativo = caixa < 0;
    final base = negativo ? c.red : c.brand;
    final escuro = Color.lerp(base, Colors.black, 0.35)!;
    final fg = textoSobre(Color.lerp(base, escuro, 0.5)!);
    final spark = _serie(todos, DateTime(ref.year, ref.month, ref.day - 29), ref).valores;
    final consumo = ent > 0 ? (sai / ent).clamp(0.0, 1.0) : (sai > 0 ? 1.0 : 0.0);
    final margem = ent > 0 ? lucro / ent * 100 : 0.0;
    final lucroNeg = lucro < 0;
    final varLucro = lucroAnt == 0 ? null : (lucro - lucroAnt) / lucroAnt.abs() * 100;

    return GestureDetector(
      // Deslize para os lados para trocar de mês
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -300) _irMes(_addMes(_mes, 1));
        if (v > 300) _irMes(_addMes(_mes, -1));
      },
      child: Semantics(
        container: true,
        label: 'Caixa acumulado ${_v(caixa)}. Lucro de ${_nomeMes(_mes)}: ${_v(lucro)}. Deslize para os lados para trocar de mês.',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 400),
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
                BotaoAnimado(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _oculto = !_oculto);
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(_ehMesAtual ? 'CAIXA ACUMULADO' : 'CAIXA ATÉ ${_mesesAbrev[_mes.month - 1].toUpperCase()}/${_mes.year}', style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
                          const Spacer(),
                          Icon(_oculto ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 16, color: fg.withValues(alpha: 0.7)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _Contagem(
                        valor: caixa,
                        formato: (v) => _oculto ? 'R\$ ••••••' : moeda(v),
                        estilo: TextStyle(color: fg, fontSize: 38, fontWeight: FontWeight.w900, letterSpacing: -1.2, height: 1.05),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 54,
                  child: AnimatedBuilder(
                    animation: _prog,
                    builder: (_, __) => CustomPaint(size: const Size(double.infinity, 54), painter: _SparkPainter(valores: spark, cor: fg, progresso: _prog.value)),
                  ),
                ),
                const SizedBox(height: 14),
                BotaoAnimado(
                  onTap: () => _resumoMes(ent, sai, lucro, lucroAnt),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: fg.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(18), border: Border.all(color: fg.withValues(alpha: 0.22))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(lucroNeg ? 'PREJUÍZO DE ${_mesesNome[_mes.month - 1].toUpperCase()}' : 'LUCRO DE ${_mesesNome[_mes.month - 1].toUpperCase()}', style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.1))),
                            _chipVariacao(varLucro, fg),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: _Contagem(valor: lucro, formato: (v) => _oculto ? 'R\$ ••••' : moeda(v), estilo: TextStyle(color: fg, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              decoration: BoxDecoration(color: fg.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
                              child: Text('Margem ${_oculto ? '••' : margem.toStringAsFixed(0)}%', style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _pilula(Icons.south_west_rounded, 'Entradas', ent, fg),
                            const SizedBox(width: 10),
                            _pilula(Icons.north_east_rounded, 'Gastos', sai, fg),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: Stack(
                            children: [
                              Container(height: 8, color: fg.withValues(alpha: 0.18)),
                              AnimatedBuilder(
                                animation: _prog,
                                builder: (_, __) => FractionallySizedBox(widthFactor: (consumo * _prog.value).clamp(0.0, 1.0), child: Container(height: 8, color: lucroNeg ? const Color(0xFFFFB4B4) : fg)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                ent > 0 ? '${(consumo * 100).toStringAsFixed(0)}% da receita virou gasto' : (sai > 0 ? 'Gastos sem receita no mês' : 'Sem movimentações no mês'),
                                style: TextStyle(color: fg.withValues(alpha: 0.85), fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Icon(Icons.touch_app_rounded, size: 15, color: fg.withValues(alpha: 0.6)),
                            const SizedBox(width: 3),
                            Text('detalhes', style: TextStyle(color: fg.withValues(alpha: 0.6), fontSize: 11.5)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pilula(IconData ic, String t, double v, Color fg) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: fg.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Container(width: 28, height: 28, decoration: BoxDecoration(color: fg.withValues(alpha: 0.16), shape: BoxShape.circle), child: Icon(ic, size: 15, color: fg)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg.withValues(alpha: 0.75))),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_v(v), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: fg))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chipVariacao(double? v, Color fg) {
    if (v == null) return Text('sem comparação', style: TextStyle(color: fg.withValues(alpha: 0.7), fontSize: 11));
    final sobe = v >= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: fg.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(sobe ? Icons.trending_up_rounded : Icons.trending_down_rounded, size: 14, color: fg),
          const SizedBox(width: 4),
          Text('${sobe ? '+' : '−'}${_pct(v.abs())} vs mês ant.', style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  /// Folha com o resumo do mês escolhido.
  void _resumoMes(double ent, double sai, double lucro, double lucroAnt) {
    HapticFeedback.selectionClick();
    final margem = ent > 0 ? lucro / ent * 100 : 0.0;
    final varL = _variacao(lucro, lucroAnt);
    _folha((ctx, c) {
      Widget linha(String t, String v, {Color? cor}) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(t, style: TextStyle(fontSize: 14, color: c.text2)),
                Flexible(child: Text(v, textAlign: TextAlign.right, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: cor ?? c.text))),
              ],
            ),
          );
      return [
        Text(_nomeMes(_mes), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1, color: c.text2)),
        const SizedBox(height: 6),
        _Contagem(valor: lucro, formato: (v) => _v(v), estilo: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -1, color: lucro < 0 ? c.red : c.text)),
        Text(lucro < 0 ? 'prejuízo no mês' : 'lucro líquido no mês', style: TextStyle(fontSize: 13, color: c.text2)),
        const SizedBox(height: 14),
        Divider(color: c.border, height: 1),
        linha('Entradas', _v(ent), cor: c.green),
        linha('Gastos', _v(sai), cor: c.red),
        linha('Margem de lucro', ent > 0 ? _pct(margem) : '—'),
        linha('Mês anterior', _v(lucroAnt)),
        linha('Variação', varL == null ? 'sem comparação' : '${varL >= 0 ? '+' : '−'}${_pct(varL.abs())}', cor: varL == null ? null : (varL >= 0 ? c.green : c.red)),
        const SizedBox(height: 10),
        _botaoLargo(c, 'Copiar relatório do mês', Icons.copy_all_rounded, () {
          Navigator.pop(ctx);
          _copiarRelatorio(_carregarMovs().where((m) => _mesmoMes(m.data, _mes)).toList(), ent, sai, lucro);
        }),
      ];
    });
  }

  Widget _botaoLargo(HotelColors c, String texto, IconData ic, VoidCallback onTap) {
    return BotaoAnimado(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.brand.withValues(alpha: 0.6), width: c.bw)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ic, size: 18, color: c.brandDark),
            const SizedBox(width: 8),
            Text(texto, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.brandDark)),
          ],
        ),
      ),
    );
  }

  /// Abre uma folha inferior padrão. [corpo] devolve os itens da coluna.
  void _folha(List<Widget> Function(BuildContext ctx, HotelColors c) corpo) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (ctx) {
        final c = ctx.c;
        return Container(
          decoration: _decoSheet(c),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99)))),
                const SizedBox(height: 18),
                ...corpo(ctx, c),
              ],
            ),
          ),
        );
      },
    );
  }

  // ───────────────────── MÉTRICAS CLICÁVEIS ─────────────────────
  Widget _kpis(HotelColors c, List<_Mov> doMes, double ent, double sai, double lucro, double entAnt, double saiAnt) {
    final hoje = DateTime.now();
    final diasNoMes = _fimMes(_mes).day;
    final diasPassados = _ehMesAtual ? hoje.day : diasNoMes;
    final entradas = doMes.where((m) => m.entrada).toList();
    final gastos = doMes.where((m) => !m.entrada).toList()..sort((a, b) => b.valor.compareTo(a.valor));
    final totalQ = globalGerenciador.listaQuartos.length;
    final ocupados = globalGerenciador.listaQuartos.where((q) => q.status == 'Ocupado').length;

    final ticket = entradas.isEmpty ? 0.0 : ent / entradas.length;
    final mediaDia = diasPassados > 0 ? ent / diasPassados : 0.0;
    final margem = ent > 0 ? lucro / ent * 100 : null;
    final projecao = _ehMesAtual && diasPassados >= 3 ? lucro / diasPassados * diasNoMes : null;
    final diasComMov = doMes.map((m) => m.data.day).toSet().length;
    final maior = gastos.isEmpty ? null : gastos.first;

    final itens = <_KpiDado>[
      _KpiDado('📥', 'Entradas', ent, (v) => _v(v), c.green, 'Tudo o que entrou no caixa em ${_nomeMes(_mes)} (check-outs).', variacao: _variacao(ent, entAnt)),
      _KpiDado('📤', 'Gastos', sai, (v) => _v(v), c.red, 'Soma de todos os gastos registrados no mês.', variacao: _variacao(sai, saiAnt), subirEhBom: false),
      _KpiDado('🧾', 'Ticket médio', ticket, (v) => _v(v), c.brand, 'Quanto cada estadia rendeu em média: entradas ÷ número de check-outs.', sub: '${entradas.length} check-out${entradas.length == 1 ? '' : 's'}'),
      _KpiDado('📆', 'Média por dia', mediaDia, (v) => _v(v), c.brand, 'Entradas ÷ dias do mês que já passaram ($diasPassados).', sub: 'de entradas'),
      if (_ehMesAtual)
        _KpiDado('🔮', 'Projeção do lucro', projecao ?? 0, (v) => projecao == null ? '—' : _v(v), (projecao ?? 0) < 0 ? c.red : c.green, 'Lucro médio por dia × dias do mês. Só aparece depois de 3 dias de dados.', sub: projecao == null ? 'precisa de 3 dias' : 'até o fim do mês')
      else
        _KpiDado('🗓️', 'Dias com movimento', diasComMov.toDouble(), (v) => '${v.round()}', c.brand, 'Em quantos dias do mês houve entrada ou gasto.', sub: 'de $diasNoMes dias'),
      _KpiDado('📊', 'Margem de lucro', margem ?? 0, (v) => margem == null ? '—' : _pct(v), (margem ?? 0) < 0 ? c.red : c.green, 'Quanto de cada R\$ 100 que entra vira lucro: lucro ÷ entradas.', sub: 'lucro sobre entradas'),
      if (_ehMesAtual)
        _KpiDado('🛏️', 'Ocupação agora', totalQ == 0 ? 0 : ocupados / totalQ * 100, (v) => totalQ == 0 ? '—' : _pct(v), c.brand, 'Quartos ocupados ÷ total de quartos neste momento.', sub: '$ocupados de $totalQ quartos')
      else
        _KpiDado('🧳', 'Estadias', entradas.length.toDouble(), (v) => '${v.round()}', c.brand, 'Quantidade de check-outs do mês.', sub: 'no mês'),
      _KpiDado('🏷️', 'Maior gasto', maior?.valor ?? 0, (v) => maior == null ? '—' : _v(v), c.red, 'O gasto individual mais alto do mês.', sub: maior == null ? 'nenhum no mês' : maior.desc),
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
      key: ValueKey('${_mes.year}${_mes.month}kpi$i'),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + i * 70),
      curve: Curves.easeOutBack,
      builder: (_, t, child) => Opacity(opacity: t.clamp(0.0, 1.0), child: Transform.scale(scale: 0.92 + 0.08 * t, child: child)),
      child: BotaoAnimado(
        onTap: () => _detalheKpi(k),
        child: HCard(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(width: 32, height: 32, alignment: Alignment.center, decoration: BoxDecoration(color: k.cor.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)), child: Emo(k.glifo, tamanho: 16)),
                  const Spacer(),
                  if (k.variacao != null) _miniVariacao(c, k),
                ],
              ),
              const SizedBox(height: 10),
              Text(k.rotulo, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: _Contagem(valor: k.valor, formato: k.formato, estilo: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: c.text, letterSpacing: -0.3))),
              if (k.sub != null) ...[
                const SizedBox(height: 2),
                Text(k.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: c.text3)),
              ],
            ],
          ),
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

  void _detalheKpi(_KpiDado k) {
    HapticFeedback.selectionClick();
    _folha((ctx, c) {
      final bom = k.variacao == null ? null : (k.subirEhBom ? k.variacao! >= 0 : k.variacao! <= 0);
      return [
        Row(
          children: [
            Container(width: 54, height: 54, alignment: Alignment.center, decoration: BoxDecoration(color: k.cor.withValues(alpha: 0.15), shape: BoxShape.circle), child: Emo(k.glifo, tamanho: 26)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(k.rotulo, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text2)),
                  _Contagem(valor: k.valor, formato: k.formato, estilo: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -0.8, color: c.text)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(k.explica, style: TextStyle(fontSize: 14, height: 1.45, color: c.text2)),
        if (k.variacao != null) ...[
          const SizedBox(height: 12),
          Selo(
            texto: '${k.variacao! >= 0 ? '▲' : '▼'} ${_pct(k.variacao!.abs())} em relação a ${_nomeMes(_addMes(_mes, -1))}',
            cor: (bom ?? true) ? c.green : c.red,
            fundo: (bom ?? true) ? c.greenSoft : c.redSoft,
          ),
        ],
        const SizedBox(height: 16),
        _botaoLargo(c, 'Perguntar à $kNomeAssistente', Icons.auto_awesome_rounded, () {
          Navigator.pop(ctx);
          abrirAssistente(context, pergunta: 'Explique minha métrica "${k.rotulo}" de ${_nomeMes(_mes)} e como melhorar.');
        }),
      ];
    });
  }

  // ───────────────────── CARTÃO PADRÃO ─────────────────────
  Widget _secao(HotelColors c, String titulo, String sub, Widget corpo, {Widget? topo, Widget? direita}) {
    return HCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                    const SizedBox(height: 2),
                    Text(sub, style: TextStyle(fontSize: 12.5, color: c.text2)),
                  ],
                ),
              ),
              if (direita != null) direita,
            ],
          ),
          if (topo != null) ...[const SizedBox(height: 12), topo],
          const SizedBox(height: 14),
          corpo,
        ],
      ),
    );
  }

  // ───────────────────── GRÁFICO: ENTRADAS × GASTOS ─────────────────────
  Widget _cardBarras(HotelColors c, List<_Mov> todos) {
    // A janela termina no mês atual; só desloca se o mês escolhido for mais antigo.
    final agora = DateTime(DateTime.now().year, DateTime.now().month);
    var fim = agora;
    if (_mes.isBefore(_addMes(agora, -5))) fim = _addMes(_mes, 5);
    final meses = List.generate(6, (i) => _addMes(fim, i - 5));
    final ent = [for (final m in meses) _soma(todos, m, true)];
    final sai = [for (final m in meses) _soma(todos, m, false)];
    final rotulos = [for (final m in meses) _mesesAbrev[m.month - 1]];
    var sel = meses.indexWhere((m) => _mesmoMes(m, _mes));
    if (sel < 0) sel = 5;
    final e = ent[sel], s = sai[sel], lucro = e - s;

    return _secao(
      c,
      'Entradas × gastos',
      'Toque num mês para ver toda a tela dele.',
      Column(
        children: [
          LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _irMes(meses[(d.localPosition.dx / (box.maxWidth / 6)).floor().clamp(0, 5)]),
              child: Semantics(
                label: 'Gráfico de barras de entradas e gastos. Mês selecionado: ${rotulos[sel]}, entradas ${_v(e)}, gastos ${_v(s)}.',
                child: AnimatedBuilder(
                  animation: _prog,
                  builder: (_, __) => CustomPaint(
                    size: Size(box.maxWidth, 200),
                    painter: _BarrasPainter(ent: ent, sai: sai, rotulos: rotulos, sel: sel, progresso: _prog.value, corEnt: c.green, corSai: c.red, corGrade: c.border, corTexto: c.text3, corTextoSel: c.text),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Container(
              key: ValueKey('b$sel$e$s'),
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
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [_legenda(c, c.green, 'Entradas'), const SizedBox(width: 16), _legenda(c, c.red, 'Gastos')]),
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
  Widget _cardLinha(HotelColors c, List<_Mov> todos, DateTime ref) {
    DateTime ini;
    if (_periodo == 3) {
      ini = DateTime(_mes.year, _mes.month, 1);
      if (!ref.isAfter(ini)) ini = DateTime(ref.year, ref.month, ref.day - 1);
    } else {
      ini = DateTime(ref.year, ref.month, ref.day - (_periodos[_periodo] - 1));
    }
    final serie = _serie(todos, ini, ref);
    final n = serie.valores.length;
    final idx = (_pontoSel ?? n - 1).clamp(0, n - 1);
    final dif = serie.valores.last - serie.valores.first;

    return _secao(
      c,
      'Evolução do caixa',
      'Arraste o dedo no gráfico para ver o saldo de cada dia.',
      topo: FiltroChips(
        opcoes: const ['7 dias', '30 dias', '90 dias', 'Mês'],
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
              Selo(texto: '${dif >= 0 ? '+' : '−'}${_v(dif.abs())} no período', cor: dif >= 0 ? c.green : c.red, fundo: dif >= 0 ? c.greenSoft : c.redSoft),
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) {
              void escolher(Offset p) {
                final i = (p.dx / box.maxWidth * (n - 1)).round().clamp(0, n - 1);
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
                  label: 'Gráfico da evolução do caixa. De ${_v(serie.valores.first)} para ${_v(serie.valores.last)}.',
                  child: AnimatedBuilder(
                    animation: _prog,
                    builder: (_, __) => CustomPaint(
                      size: Size(box.maxWidth, 190),
                      painter: _LinhaPainter(valores: serie.valores, progresso: _prog.value, sel: idx, cor: c.brand, corGrade: c.border, corTexto: c.text3, corFundo: c.surface, rotuloIni: _dm(serie.dias.first), rotuloFim: _dm(serie.dias.last)),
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

  // ───────────────────── GRÁFICO: PARA ONDE O DINHEIRO FOI ─────────────────────
  Widget _cardCategorias(HotelColors c, List<_Mov> doMes, double sai) {
    final mapa = <String, double>{};
    for (final m in doMes.where((m) => !m.entrada)) {
      mapa[m.cat] = (mapa[m.cat] ?? 0) + m.valor;
    }
    final ordenado = mapa.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final paleta = [c.brand, c.red, kAmarelo, c.green, const Color(0xFF8B5CF6), const Color(0xFF14B8A6)];
    final selIdx = _catFiltro == null ? -1 : ordenado.indexWhere((e) => e.key == _catFiltro);
    final sel = selIdx >= 0 ? selIdx : null;

    void alternar(String cat) {
      HapticFeedback.selectionClick();
      setState(() {
        _catFiltro = _catFiltro == cat ? null : cat;
        _filtro = _catFiltro == null ? _filtro : 2;
      });
    }

    return _secao(
      c,
      'Para onde o dinheiro foi',
      'Toque numa fatia ou categoria para filtrar as movimentações.',
      ordenado.isEmpty
          ? Row(children: [
              const Emo('🎉', tamanho: 20),
              const SizedBox(width: 8),
              Expanded(child: Text('Nenhum gasto neste mês.', style: TextStyle(fontSize: 13, color: c.text2))),
            ])
          : LayoutBuilder(
              builder: (context, box) {
                final tam = math.min(box.maxWidth, 200.0);
                final rosca = GestureDetector(
                  onTapDown: (d) {
                    final centro = Offset(tam / 2, tam / 2);
                    final v = d.localPosition - centro;
                    if (v.distance < tam * 0.22 || v.distance > tam / 2 + 8) {
                      setState(() => _catFiltro = null);
                      return;
                    }
                    var ang = math.atan2(v.dy, v.dx) + math.pi / 2;
                    if (ang < 0) ang += 2 * math.pi;
                    var acum = 0.0;
                    for (final e in ordenado) {
                      acum += e.value / sai * 2 * math.pi;
                      if (ang <= acum) {
                        alternar(e.key);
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
                            painter: _DonutPainter(valores: [for (final e in ordenado) e.value], cores: [for (var i = 0; i < ordenado.length; i++) paleta[i % paleta.length]], sel: sel, progresso: _prog.value, fundo: c.border),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(sel == null ? 'Total' : ordenado[sel].key, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w700)),
                            SizedBox(width: tam * 0.5, child: FittedBox(fit: BoxFit.scaleDown, child: Text(_v(sel == null ? sai : ordenado[sel].value), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.text)))),
                            if (sel != null) Text(_pct(ordenado[sel].value / sai * 100), style: TextStyle(fontSize: 12, color: c.text3, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                  ),
                );

                return Column(
                  children: [
                    Center(child: rosca),
                    const SizedBox(height: 10),
                    ...ordenado.asMap().entries.map((en) {
                      final e = en.value;
                      final pct = sai > 0 ? e.value / sai : 0.0;
                      final ativo = _catFiltro == e.key;
                      final cor = paleta[en.key % paleta.length];
                      return BotaoAnimado(
                        onTap: () => alternar(e.key),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: ativo ? cor.withValues(alpha: 0.14) : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: ativo ? cor.withValues(alpha: 0.7) : Colors.transparent, width: c.bw),
                          ),
                          child: Row(
                            children: [
                              Container(width: 36, height: 36, alignment: Alignment.center, decoration: BoxDecoration(color: cor.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(11)), child: Emo(_emojiCat(e.key), tamanho: 18)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: Text(e.key, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.text))),
                                        Text(_v(e.value), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.text)),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(99),
                                            child: TweenAnimationBuilder<double>(
                                              key: ValueKey('cat${_mes.month}${e.key}'),
                                              tween: Tween(begin: 0, end: pct),
                                              duration: const Duration(milliseconds: 700),
                                              curve: Curves.easeOutCubic,
                                              builder: (_, v, __) => LinearProgressIndicator(value: v, minHeight: 6, backgroundColor: c.track, color: cor),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text('${(pct * 100).toStringAsFixed(0)}%', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.text3)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
    );
  }

  // ───────────────────── GRÁFICO: DIAS DA SEMANA ─────────────────────
  Widget _cardSemana(HotelColors c, List<_Mov> doMes) {
    final soma = List<double>.filled(7, 0);
    final qtd = List<int>.filled(7, 0);
    for (final m in doMes.where((m) => m.entrada)) {
      soma[m.data.weekday - 1] += m.valor;
      qtd[m.data.weekday - 1]++;
    }
    final maxV = soma.reduce(math.max);
    final melhor = maxV > 0 ? soma.indexOf(maxV) : -1;
    final foco = _diaSel ?? melhor;

    return _secao(
      c,
      'Dias que mais faturam',
      'Entradas de ${_mesesNome[_mes.month - 1]} por dia da semana. Toque numa barra.',
      maxV == 0
          ? Center(child: Text('Sem entradas neste mês.', style: TextStyle(color: c.text2, fontSize: 13)))
          : Column(
              children: [
                for (var i = 0; i < 7; i++)
                  BotaoAnimado(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _diaSel = _diaSel == i ? null : i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
                      decoration: BoxDecoration(color: foco == i ? c.brandSoft : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        children: [
                          SizedBox(width: 36, child: Text(_diasSemanaCurto[i], style: TextStyle(fontSize: 13, fontWeight: i == melhor ? FontWeight.w800 : FontWeight.w600, color: i == melhor ? c.text : c.text2))),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (_, box) => TweenAnimationBuilder<double>(
                                key: ValueKey('semana${_mes.month}$i${soma[i]}'),
                                tween: Tween(begin: 0, end: soma[i] / maxV),
                                duration: Duration(milliseconds: 600 + i * 80),
                                curve: Curves.easeOutCubic,
                                builder: (_, v, __) => Stack(
                                  children: [
                                    Container(height: 14, decoration: BoxDecoration(color: c.border.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(99))),
                                    Container(height: 14, width: math.max(v > 0 ? 8.0 : 0.0, box.maxWidth * v), decoration: BoxDecoration(color: i == melhor ? c.green : c.brand.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(99))),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(width: 86, child: Text(_v(soma[i]), textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.text))),
                        ],
                      ),
                    ),
                  ),
                if (foco >= 0) ...[
                  const SizedBox(height: 8),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Row(
                      key: ValueKey('f$foco'),
                      children: [
                        Emo(foco == melhor ? '🏆' : '📌', tamanho: 16),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            foco == melhor
                                ? 'A ${_diasSemanaLongo[foco]} é o seu melhor dia: ${_v(soma[foco])} em ${qtd[foco]} check-out${qtd[foco] == 1 ? '' : 's'}.'
                                : 'Na ${_diasSemanaLongo[foco]}: ${_v(soma[foco])} em ${qtd[foco]} check-out${qtd[foco] == 1 ? '' : 's'}.',
                            style: TextStyle(fontSize: 12.5, color: c.text2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  // ───────────────────── AURORA (IA) ─────────────────────
  List<String> _dicas(List<_Mov> doMes, double ent, double sai, double lucro, double lucroAnt) {
    final dicas = <String>[];
    dicas.add(_insight(doMes, lucro, sai));
    final v = _variacao(lucro, lucroAnt);
    if (v != null) {
      dicas.add('Seu lucro de ${_mesesNome[_mes.month - 1]} está ${_pct(v.abs())} ${v >= 0 ? 'acima' : 'abaixo'} do mês anterior (${moeda(lucroAnt)}).');
    }
    final entradas = doMes.where((m) => m.entrada).toList()..sort((a, b) => b.valor.compareTo(a.valor));
    if (entradas.isNotEmpty) {
      dicas.add('Seu maior check-out do mês foi de ${moeda(entradas.first.valor)} (${entradas.first.desc}).');
    }
    final soma = List<double>.filled(7, 0);
    for (final m in entradas) {
      soma[m.data.weekday - 1] += m.valor;
    }
    final mx = soma.reduce(math.max);
    if (mx > 0) dicas.add('O dia que mais fatura é a ${_diasSemanaLongo[soma.indexOf(mx)]}. Vale caprichar nas ofertas para esse dia.');
    if (_ehMesAtual && DateTime.now().day >= 3) {
      final proj = lucro / DateTime.now().day * _fimMes(_mes).day;
      dicas.add('No ritmo de hoje, ${_mesesNome[_mes.month - 1]} deve fechar com ${moeda(proj)} de lucro.');
    }
    if (sai > 0 && ent > 0) {
      dicas.add('Para cada R\$ 100 que entram, ${(sai / ent * 100).toStringAsFixed(0)} reais saem em gastos.');
    }
    return dicas;
  }

  String _insight(List<_Mov> doMes, double lucro, double sai) {
    if (doMes.isEmpty) {
      return 'Ainda não há movimentações neste mês. Registre um gasto ou faça um check-in e eu analiso tudo para você.';
    }
    final mapa = <String, double>{};
    for (final m in doMes.where((m) => !m.entrada)) {
      mapa[m.cat] = (mapa[m.cat] ?? 0) + m.valor;
    }
    final abertura = lucro < 0 ? 'Atenção: o caixa do mês está negativo em ${moeda(lucro.abs())}. ' : 'O caixa do mês está positivo em ${moeda(lucro)}. ';
    if (mapa.isEmpty) return '${abertura}Nenhum gasto registrado no mês.';
    final top = mapa.entries.reduce((a, b) => a.value >= b.value ? a : b);
    final pct = sai > 0 ? (top.value / sai * 100).toStringAsFixed(0) : '0';
    return '$abertura${top.key} é o maior gasto ($pct% das saídas). Quer que eu procure onde economizar?';
  }

  Widget _aurora(HotelColors c, List<_Mov> doMes, double ent, double sai, double lucro, double lucroAnt) {
    final dicas = _dicas(doMes, ent, sai, lucro, lucroAnt);
    final i = _dica % dicas.length;
    const perguntas = <(String, String)>[
      ('📊', 'Resumo do mês'),
      ('🧾', 'Maiores gastos'),
      ('💰', 'Como está o caixa?'),
      ('✂️', 'Onde posso economizar?'),
      ('🚀', 'Como aumentar meu lucro?'),
      ('🔮', 'Previsão de fechamento do mês'),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        gradient: c.hc ? null : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c.brandSoft, c.surface]),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.brand.withValues(alpha: c.hc ? 1 : 0.55), width: c.bw),
        boxShadow: c.hc ? const [] : [BoxShadow(color: c.brand.withValues(alpha: 0.18), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: 'Abrir assistente $kNomeAssistente',
            child: BotaoAnimado(
              onTap: () => abrirAssistente(context),
              child: Row(
                children: [
                  const AvatarAssistente(tamanho: 46, online: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(kNomeAssistente, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text)),
                        Text('Sua assistente financeira com IA', style: TextStyle(fontSize: 12, color: c.text2)),
                      ],
                    ),
                  ),
                  Container(width: 34, height: 34, decoration: BoxDecoration(color: c.brand, shape: BoxShape.circle), child: Icon(Icons.arrow_forward_rounded, size: 18, color: c.onBrand)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Toque no balão para ver a próxima dica
          BotaoAnimado(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _dica++);
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              decoration: BoxDecoration(
                color: c.bg.withValues(alpha: 0.7),
                borderRadius: const BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(16), bottomLeft: Radius.circular(16), bottomRight: Radius.circular(16)),
                border: Border.all(color: c.border, width: c.bw),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (ch, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween<Offset>(begin: const Offset(0.08, 0), end: Offset.zero).animate(a), child: ch)),
                    child: Align(
                      key: ValueKey('${_mes.month}dica$i'),
                      alignment: Alignment.centerLeft,
                      child: Text(dicas[i], style: TextStyle(fontSize: 13, height: 1.4, color: c.text)),
                    ),
                  ),
                  if (dicas.length > 1) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (var k = 0; k < dicas.length; k++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.only(right: 4),
                            width: k == i ? 16 : 6,
                            height: 6,
                            decoration: BoxDecoration(color: k == i ? c.brand : c.border, borderRadius: BorderRadius.circular(99)),
                          ),
                        const Spacer(),
                        Text('toque para a próxima dica', style: TextStyle(fontSize: 11, color: c.text3)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('Pergunte à $kNomeAssistente', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.text2)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in perguntas)
                BotaoAnimado(
                  onTap: () => abrirAssistente(context, pergunta: p.$2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.brand.withValues(alpha: 0.5), width: c.bw)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Emo(p.$1, tamanho: 14),
                      const SizedBox(width: 6),
                      Text(p.$2, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.text)),
                    ]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          _botaoLargo(c, 'Copiar relatório do mês', Icons.copy_all_rounded, () => _copiarRelatorio(doMes, ent, sai, lucro)),
        ],
      ),
    );
  }

  /// Monta um resumo em texto e copia (dá para colar no WhatsApp ou e-mail).
  void _copiarRelatorio(List<_Mov> doMes, double ent, double sai, double lucro) {
    final porCat = <String, double>{};
    for (final m in doMes.where((m) => !m.entrada)) {
      porCat[m.cat] = (porCat[m.cat] ?? 0) + m.valor;
    }
    final cats = porCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final b = StringBuffer()
      ..writeln('Relatório financeiro - ${_nomeMes(_mes)}')
      ..writeln('Pousada: ${globalNomePousada.value}')
      ..writeln()
      ..writeln('Entradas: ${moeda(ent)}')
      ..writeln('Gastos: ${moeda(sai)}')
      ..writeln('Lucro líquido: ${moeda(lucro)}');
    if (ent > 0) b.writeln('Margem de lucro: ${_pct(lucro / ent * 100)}');
    if (cats.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Gastos por categoria:');
      for (final e in cats) {
        b.writeln('- ${e.key}: ${moeda(e.value)}');
      }
    }
    Clipboard.setData(ClipboardData(text: b.toString().trim()));
    HapticFeedback.mediumImpact();
    aviso(context, 'Relatório copiado. É só colar onde quiser.');
  }

  // ───────────────────── MOVIMENTAÇÕES ─────────────────────
  Widget _campoBusca(HotelColors c) {
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: c.border, width: c.bw)),
      child: TextField(
        onChanged: (t) => setState(() => _busca = t.trim()),
        cursorColor: c.brand,
        style: TextStyle(color: c.text, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'Buscar movimentação...',
          hintStyle: TextStyle(color: c.text3),
          prefixIcon: Icon(Icons.search_rounded, color: c.text3),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, _Mov m) {
    final c = context.c;
    final cor = m.entrada ? c.green : c.red;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: BotaoAnimado(
        onTap: () => _detalhe(m),
        child: HCard(
          radius: 16,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(width: 42, height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: m.entrada ? c.greenSoft : c.redSoft, borderRadius: BorderRadius.circular(13)), child: Emo(_emojiCat(m.cat), tamanho: 20)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.desc, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.text)),
                    Text('${m.cat} · ${_hhmm(m.data)}', style: TextStyle(fontSize: 12, color: c.text2)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('${m.entrada ? '+' : '-'} ${_v(m.valor)}', style: TextStyle(fontWeight: FontWeight.w800, color: cor, fontSize: 14)),
            ],
          ),
        ),
      ),
    );
  }

  void _detalhe(_Mov m) {
    HapticFeedback.selectionClick();
    _folha((ctx, c) {
      final cor = m.entrada ? c.green : c.red;
      Widget linha(String t, String v) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(t, style: TextStyle(fontSize: 14, color: c.text2)),
                Flexible(child: Text(v, textAlign: TextAlign.right, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text))),
              ],
            ),
          );
      return [
        Center(
          child: Column(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.5, end: 1),
                duration: const Duration(milliseconds: 600),
                curve: Curves.elasticOut,
                builder: (_, v, ch) => Transform.scale(scale: v, child: ch),
                child: Container(width: 64, height: 64, alignment: Alignment.center, decoration: BoxDecoration(color: m.entrada ? c.greenSoft : c.redSoft, shape: BoxShape.circle), child: Emo(_emojiCat(m.cat), tamanho: 30)),
              ),
              const SizedBox(height: 12),
              Text('${m.entrada ? '+' : '-'} ${moeda(m.valor)}', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: cor)),
              const SizedBox(height: 6),
              Selo(texto: m.entrada ? 'Entrada' : 'Gasto', cor: cor, fundo: m.entrada ? c.greenSoft : c.redSoft),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Divider(color: c.border, height: 1),
        linha('Descrição', m.desc),
        linha('Categoria', m.cat),
        linha('Data', '${dataBr(m.data)} às ${_hhmm(m.data)}'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _botaoLargo(c, 'Copiar valor', Icons.copy_rounded, () {
                Clipboard.setData(ClipboardData(text: moeda(m.valor)));
                Navigator.pop(ctx);
                aviso(context, 'Valor copiado');
              }),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _botaoLargo(c, 'Só ${m.cat}', Icons.filter_alt_rounded, () {
                Navigator.pop(ctx);
                setState(() {
                  _catFiltro = m.cat;
                  _filtro = m.entrada ? 1 : 2;
                });
              }),
            ),
          ],
        ),
      ];
    });
  }

  // ───────────────────── NOVO GASTO ─────────────────────
  void _novoGasto() {
    final descCtrl = TextEditingController();
    final valorCtrl = TextEditingController();
    var cat = 'Outros';
    String? erro;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setS) {
          final c = ctx.c;
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Container(
              decoration: _decoSheet(c),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99)))),
                    const SizedBox(height: 18),
                    Text('Registrar gasto', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: c.text)),
                    const SizedBox(height: 16),
                    TextField(
                      controller: valorCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [MoedaInputFormatter()],
                      cursorColor: c.brand,
                      onChanged: (_) {
                        if (erro != null) setS(() => erro = null);
                      },
                      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: c.red),
                      decoration: deco(ctx, 'Valor *').copyWith(hintText: 'R\$ 0,00'),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [20, 50, 100, 200, 500].map((v) {
                        return BotaoAnimado(
                          onTap: () => setS(() {
                            final novo = MoedaInputFormatter.paraValor(valorCtrl.text) + v;
                            valorCtrl.text = MoedaInputFormatter.deValor(novo);
                            erro = null;
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.border, width: c.bw)),
                            child: Text('+ $v', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.text2)),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                    Text('Categoria', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.text2)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _catsGasto.map((k) {
                        final sel = cat == k.$2;
                        return BotaoAnimado(
                          onTap: () => setS(() => cat = k.$2),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(color: sel ? c.brand : c.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: sel ? c.brand : c.border, width: c.bw)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Emo(k.$1, tamanho: 14),
                              const SizedBox(width: 6),
                              Text(k.$2, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: sel ? c.onBrand : c.text2)),
                            ]),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    campo(ctx, descCtrl, cat == 'Outros' ? 'Nome do gasto *' : 'Descrição (opcional)', formatadores: const [TextoCurtoFormatter(max: 40)], capitalizacao: TextCapitalization.sentences),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      alignment: Alignment.topLeft,
                      child: erro == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(padding: const EdgeInsets.only(top: 10), child: Text(erro!, style: TextStyle(color: c.red, fontSize: 13, fontWeight: FontWeight.w700))),
                    ),
                    const SizedBox(height: 18),
                    BotaoAnimado(
                      onTap: () {
                        final valor = MoedaInputFormatter.paraValor(valorCtrl.text);
                        if (valor <= 0) {
                          setS(() => erro = 'Informe um valor maior que zero.');
                          return;
                        }
                        final d = descCtrl.text.trim();
                        if (cat == 'Outros' && d.length < 3) {
                          setS(() => erro = 'Escreva o nome do gasto (ex.: Conserto da porta).');
                          return;
                        }
                        globalGerenciador.adicionarGasto(d.isEmpty ? cat : '$cat · $d', valor);
                        Navigator.pop(ctx);
                        setState(() {
                          _mes = DateTime(DateTime.now().year, DateTime.now().month);
                        });
                        _reanimar();
                        aviso(context, 'Gasto de ${moeda(valor)} registrado');
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.red, borderRadius: BorderRadius.circular(16)),
                        child: Text('Salvar gasto', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: textoSobre(c.red))),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        });
      },
    );
  }
}

class _KpiDado {
  final String glifo;
  final String rotulo;
  final double valor;
  final String Function(double) formato;
  final Color cor;
  final String explica;
  final String? sub;
  final double? variacao;
  final bool subirEhBom;
  _KpiDado(this.glifo, this.rotulo, this.valor, this.formato, this.cor, this.explica, {this.sub, this.variacao, this.subirEhBom = true});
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