import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../models/quartos.dart';
import '../models/reserva.dart';

const _mesesNome = [
  'Janeiro', 'Fevereiro', 'Março', 'Abril', 'Maio', 'Junho',
  'Julho', 'Agosto', 'Setembro', 'Outubro', 'Novembro', 'Dezembro',
];
const _diasCurto = ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'];
const _diasLongo = [
  'Segunda-feira', 'Terça-feira', 'Quarta-feira', 'Quinta-feira',
  'Sexta-feira', 'Sábado', 'Domingo',
];

DateTime _maisDias(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

// =============================================================================
//  AGENDA
// =============================================================================
class AgendaScreen extends StatefulWidget {
  const AgendaScreen({super.key});

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  late DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _sel = soDia(DateTime.now());
  int _dir = 1;
  int? _filtroQuartoId; // dbId do quarto filtrado (null = todos)

  @override
  void initState() {
    super.initState();
    globalReservas.addListener(_ouvir);
  }

  @override
  void dispose() {
    globalReservas.removeListener(_ouvir);
    super.dispose();
  }

  void _ouvir() {
    if (mounted) setState(() {});
  }

  List<Reserva> get _reservas {
    final l = globalReservas.ativas;
    return _filtroQuartoId == null ? l : l.where((r) => r.quartoDbId == _filtroQuartoId).toList();
  }

  void _irMes(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _dir = delta;
      _mes = DateTime(_mes.year, _mes.month + delta);
    });
  }

  void _hoje() {
    final h = soDia(DateTime.now());
    HapticFeedback.selectionClick();
    setState(() {
      _dir = h.isBefore(_mes) ? -1 : 1;
      _mes = DateTime(h.year, h.month);
      _sel = h;
    });
  }

  // ───────────────────── BUILD ─────────────────────
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _topo(c),
            if (globalGerenciador.listaQuartos.length > 1) ...[
              const SizedBox(height: 12),
              _chipsQuartos(c),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final largo = box.maxWidth >= 760;
                  if (largo) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [_cardCalendario(c)])),
                        const SizedBox(width: 16),
                        Expanded(flex: 6, child: ListView(padding: const EdgeInsets.only(bottom: 24), children: _painelDia(c))),
                      ],
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [_cardCalendario(c), const SizedBox(height: 14), ..._painelDia(c)],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topo(HotelColors c) {
    final proximas = globalReservas.ativas.where((r) => r.aguardando && !r.entrada.isBefore(soDia(DateTime.now()))).length;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Agenda', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: c.text)),
              Text(
                proximas == 0 ? 'Nenhuma chegada prevista' : '$proximas chegada(s) prevista(s)',
                style: TextStyle(fontSize: 13, color: c.text2),
              ),
            ],
          ),
        ),
        BotaoSolido(label: 'Reservar', glifo: '+', color: c.brand, onTap: () => _novaReserva(dia: _sel)),
      ],
    );
  }

  Widget _chipsQuartos(HotelColors c) {
    final quartos = globalGerenciador.listaQuartos;
    Widget chip(String texto, bool ativo, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: BotaoAnimado(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: ativo ? c.brand : c.surface,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: ativo ? c.brand : c.border, width: c.bw),
              ),
              child: Text(texto, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ativo ? c.onBrand : c.text2)),
            ),
          ),
        );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('Todos os quartos', _filtroQuartoId == null, () => setState(() => _filtroQuartoId = null)),
          for (final q in quartos)
            if (q.dbId != null) chip('Quarto ${q.id}', _filtroQuartoId == q.dbId, () => setState(() => _filtroQuartoId = q.dbId)),
        ],
      ),
    );
  }

  // ───────────────────── CALENDÁRIO ─────────────────────
  Widget _cardCalendario(HotelColors c) {
    return HCard(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
      child: Column(
        children: [
          Row(
            children: [
              _setaMes(c, Icons.chevron_left_rounded, 'Mês anterior', () => _irMes(-1)),
              Expanded(
                child: BotaoAnimado(
                  onTap: _hoje,
                  child: Column(
                    children: [
                      Text(
                        _mesesNome[_mes.month - 1],
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.text, letterSpacing: -0.2),
                      ),
                      Text('${_mes.year} · toque para voltar a hoje', style: TextStyle(fontSize: 11, color: c.text3)),
                    ],
                  ),
                ),
              ),
              _setaMes(c, Icons.chevron_right_rounded, 'Próximo mês', () => _irMes(1)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final d in _diasCurto)
                Expanded(
                  child: Center(
                    child: Text(d, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c.text3)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -250) _irMes(1);
              if (v > 250) _irMes(-1);
            },
            child: AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: Offset(0.12 * _dir, 0), end: Offset.zero).animate(anim),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(key: ValueKey(_mes), child: _grade(c)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              _legenda(c, c.green, 'Chegada'),
              _legenda(c, kAmarelo, 'Saída'),
              _legenda(c, c.brand.withValues(alpha: 0.35), 'Mais ocupado = mais forte'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _setaMes(HotelColors c, IconData icone, String dica, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: dica,
      child: BotaoAnimado(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(12)),
          child: Icon(icone, color: c.brandDark, size: 26),
        ),
      ),
    );
  }

  Widget _legenda(HotelColors c, Color cor, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(texto, style: TextStyle(fontSize: 11, color: c.text2)),
      ],
    );
  }

  Widget _grade(HotelColors c) {
    final primeiro = DateTime(_mes.year, _mes.month, 1);
    final offset = primeiro.weekday % 7; // domingo = 0
    final diasNoMes = DateTime(_mes.year, _mes.month + 1, 0).day;
    final linhas = ((offset + diasNoMes) / 7).ceil();
    final hoje = soDia(DateTime.now());
    final reservas = _reservas;
    final totalQuartos = _filtroQuartoId != null ? 1 : math.max(1, globalGerenciador.listaQuartos.length);

    return Column(
      children: [
        for (var l = 0; l < linhas; l++)
          Row(
            children: [
              for (var k = 0; k < 7; k++)
                Expanded(child: _celula(c, l * 7 + k - offset + 1, diasNoMes, hoje, reservas, totalQuartos)),
            ],
          ),
      ],
    );
  }

  Widget _celula(HotelColors c, int n, int diasNoMes, DateTime hoje, List<Reserva> reservas, int totalQuartos) {
    if (n < 1 || n > diasNoMes) return const SizedBox(height: 52);
    final d = DateTime(_mes.year, _mes.month, n);
    final ocup = reservas.where((r) => r.ocupa(d)).length;
    final cheg = reservas.any((r) => r.entrada == d);
    final sai = reservas.any((r) => r.saida == d);
    final sel = d == _sel;
    final ehHoje = d == hoje;
    final passado = d.isBefore(hoje);
    final intens = (ocup / totalQuartos).clamp(0.0, 1.0);

    final fundo = sel
        ? c.brand
        : (ocup > 0 ? c.brand.withValues(alpha: 0.10 + 0.25 * intens) : Colors.transparent);
    final txt = sel ? c.onBrand : (passado ? c.text3 : c.text);

    return Semantics(
      button: true,
      selected: sel,
      label: '$n de ${_mesesNome[_mes.month - 1]}, $ocup quarto(s) reservado(s)',
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: BotaoAnimado(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _sel = d);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 48,
            decoration: BoxDecoration(
              color: fundo,
              borderRadius: BorderRadius.circular(12),
              border: ehHoje && !sel ? Border.all(color: c.brand, width: 1.6) : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('$n', style: TextStyle(fontSize: 14, fontWeight: ehHoje || sel ? FontWeight.w800 : FontWeight.w600, color: txt)),
                const SizedBox(height: 3),
                SizedBox(
                  height: 6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (cheg) _ponto(sel ? c.onBrand : c.green),
                      if (sai) _ponto(sel ? c.onBrand : kAmarelo),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _ponto(Color cor) => Container(
        width: 6,
        height: 6,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
      );

  // ───────────────────── PAINEL DO DIA ─────────────────────
  List<Widget> _painelDia(HotelColors c) {
    final d = _sel;
    final hoje = soDia(DateTime.now());
    final reservas = _reservas;

    final cheg = reservas.where((r) => r.aguardando && r.entrada == d).toList();
    final sai = reservas.where((r) => r.saida == d).toList();
    final hosp = reservas.where((r) => r.ocupa(d) && r.entrada != d && !(r.aguardando && r.entrada == d)).toList();

    // Hoje: quartos ocupados que não vieram de reserva (check-in direto no balcão)
    final semReserva = <Quarto>[];
    if (d == hoje) {
      for (final q in globalGerenciador.listaQuartos) {
        if (q.status != 'Ocupado') continue;
        if (_filtroQuartoId != null && q.dbId != _filtroQuartoId) continue;
        final veioDeReserva = globalReservas.ativas.any((r) => r.emEstadia && r.quartoDbId == q.dbId);
        if (!veioDeReserva) semReserva.add(q);
      }
    }

    final vazio = cheg.isEmpty && sai.isEmpty && hosp.isEmpty && semReserva.isEmpty;
    final rotuloDia = '${_diasLongo[d.weekday - 1]}, ${d.day} de ${_mesesNome[d.month - 1].toLowerCase()}';

    return [
      Row(
        children: [
          Expanded(
            child: Text(
              d == hoje ? 'Hoje · $rotuloDia' : rotuloDia,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.text),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      if (vazio)
        HCard(
          child: Column(
            children: [
              const SizedBox(height: 6),
              IconChip(glifo: '📅', bg: c.brandSoft, tamanho: 26),
              const SizedBox(height: 12),
              Text('Nada previsto para este dia', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.text)),
              const SizedBox(height: 4),
              Text('Toque em reservar para agendar um hóspede.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: c.text2)),
              const SizedBox(height: 14),
              BotaoSolido(
                label: d.isBefore(hoje) ? 'Escolher outra data' : 'Reservar neste dia',
                glifo: '+',
                color: c.brand,
                onTap: () => d.isBefore(hoje) ? _hoje() : _novaReserva(dia: d),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ..._secao(c, '🛬', 'Chegadas', cheg, 'chega', c.green, c.greenSoft),
      ..._secao(c, '🛏️', 'Hospedados', hosp, 'hospedado', c.brandDark, c.brandSoft),
      ..._secao(c, '🛫', 'Saídas', sai, 'sai', kAmarelo, kAmarelo.withValues(alpha: 0.15)),
      if (semReserva.isNotEmpty) ...[
        _tituloSecao(c, '🔑', 'Hospedados agora (sem reserva)', semReserva.length),
        for (final q in semReserva)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: HCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  _caixaQuarto(c, q.id),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      (q.hospedePrincipal ?? 'Hóspede'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text),
                    ),
                  ),
                  Selo(texto: 'no quarto', cor: c.brandDark, fundo: c.brandSoft),
                ],
              ),
            ),
          ),
      ],
    ];
  }

  Widget _tituloSecao(HotelColors c, String glifo, String titulo, int n) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          Emo(glifo, tamanho: 16),
          const SizedBox(width: 8),
          Text(
            '${titulo.toUpperCase()} ($n)',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: c.text2),
          ),
        ],
      ),
    );
  }

  List<Widget> _secao(HotelColors c, String glifo, String titulo, List<Reserva> itens, String papel, Color cor, Color fundo) {
    if (itens.isEmpty) return [];
    return [
      _tituloSecao(c, glifo, titulo, itens.length),
      for (final r in itens) Padding(padding: const EdgeInsets.only(bottom: 10), child: _cartao(c, r, papel, cor, fundo)),
    ];
  }

  Widget _caixaQuarto(HotelColors c, String numero) {
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.border, width: c.bw)),
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(numero, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.brandDark)),
        ),
      ),
    );
  }

  Widget _cartao(HotelColors c, Reserva r, String papel, Color cor, Color fundo) {
    final hoje = soDia(DateTime.now());
    final podeCheckIn = r.aguardando && !r.entrada.isAfter(hoje);

    return HCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _caixaQuarto(c, r.quartoNumero),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text)),
                    const SizedBox(height: 2),
                    Text(
                      '${r.periodo} · ${r.noites} noite${r.noites == 1 ? '' : 's'}',
                      style: TextStyle(fontSize: 12.5, color: c.text2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Selo(texto: papel, cor: cor, fundo: fundo),
            ],
          ),
          if (r.telefone.trim().isNotEmpty || r.obs.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            if (r.telefone.trim().isNotEmpty)
              Text('📞 ${r.telefone}', style: TextStyle(fontSize: 12.5, color: c.text2)),
            if (r.obs.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('📝 ${r.obs}', style: TextStyle(fontSize: 12.5, color: c.text2)),
              ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (podeCheckIn) BotaoSolido(label: 'Fazer check-in', glifo: '✓', color: c.green, onTap: () => _fazerCheckIn(r)),
              if (r.telefone.trim().isNotEmpty)
                BotaoSolido(
                  label: 'Copiar telefone',
                  glifo: '📋',
                  color: c.brandSoft,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: r.telefone));
                    aviso(context, 'Telefone copiado');
                  },
                ),
              if (r.aguardando) BotaoSolido(label: 'Cancelar', color: c.redSoft, onTap: () => _cancelar(r)),
            ],
          ),
        ],
      ),
    );
  }

  // ───────────────────── AÇÕES ─────────────────────
  Future<bool> _confirmar(String titulo, String texto, String rotuloOk, {bool perigo = false}) async {
    final c = context.c;
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: c.border, width: c.bw)),
        title: Text(titulo, style: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w800)),
        content: Text(texto, style: TextStyle(color: c.text2, fontSize: 14, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: c.text2),
            child: const Text('Voltar', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          BotaoSolido(label: rotuloOk, color: perigo ? c.red : c.brand, onTap: () => Navigator.pop(ctx, true)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _fazerCheckIn(Reserva r) async {
    final g = globalGerenciador;
    final i = g.listaQuartos.indexWhere((q) => q.dbId == r.quartoDbId);
    if (i < 0) {
      aviso(context, 'Quarto não encontrado. Ele pode ter sido removido.', erro: true);
      return;
    }
    final q = g.listaQuartos[i];
    if (q.status == 'Ocupado') {
      aviso(context, 'O quarto ${q.id} ainda está ocupado${(q.hospedePrincipal ?? '').isEmpty ? '' : ' por ${q.hospedePrincipal}'}. Faça o check-out antes.', erro: true);
      return;
    }
    final ok = await _confirmar('Fazer check-in?', '${r.nome} entra agora no quarto ${q.id}.', 'Fazer check-in');
    if (!ok || !mounted) return;

    g.realizarCheckInCompleto(
      index: i,
      nome: r.nome,
      cpf: r.cpf,
      telefone: r.telefone,
      placa: '',
      listaAcompanhantes: [],
    );
    await globalReservas.marcarEmEstadia(r);
    if (!mounted) return;
    setState(() {});
    aviso(context, 'Check-in feito no quarto ${q.id}');
  }

  Future<void> _cancelar(Reserva r) async {
    final ok = await _confirmar('Cancelar reserva?', 'A reserva de ${r.nome} (quarto ${r.quartoNumero}, ${r.periodo}) será cancelada e o quarto fica livre nesse período.', 'Cancelar reserva', perigo: true);
    if (!ok || !mounted) return;
    await globalReservas.cancelar(r);
    if (!mounted) return;
    aviso(context, 'Reserva cancelada');
  }

  Future<void> _novaReserva({DateTime? dia}) async {
    if (globalGerenciador.listaQuartos.isEmpty) {
      aviso(context, 'Cadastre um quarto antes de agendar.', erro: true);
      return;
    }
    final inicio = soDia(dia ?? DateTime.now());
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NovaReservaSheet(diaInicial: inicio.isBefore(soDia(DateTime.now())) ? soDia(DateTime.now()) : inicio, quartoInicialId: _filtroQuartoId),
    );
    if (ok == true && mounted) aviso(context, 'Reserva criada');
  }
}

// =============================================================================
//  FOLHA "NOVA RESERVA"
// =============================================================================
class _NovaReservaSheet extends StatefulWidget {
  final DateTime diaInicial;
  final int? quartoInicialId;
  const _NovaReservaSheet({required this.diaInicial, this.quartoInicialId});

  @override
  State<_NovaReservaSheet> createState() => _NovaReservaSheetState();
}

class _NovaReservaSheetState extends State<_NovaReservaSheet> {
  late DateTime _entrada = soDia(widget.diaInicial);
  late DateTime _saida = _maisDias(_entrada, 1);
  Quarto? _quarto;
  bool _salvando = false;
  String? _erroServidor;

  final _nome = TextEditingController();
  final _cpf = TextEditingController();
  final _tel = TextEditingController();
  final _obs = TextEditingController();

  @override
  void initState() {
    super.initState();
    final l = globalGerenciador.listaQuartos;
    if (widget.quartoInicialId != null) {
      for (final q in l) {
        if (q.dbId == widget.quartoInicialId) _quarto = q;
      }
    }
    _nome.addListener(() => setState(() {}));
    _cpf.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nome.dispose();
    _cpf.dispose();
    _tel.dispose();
    _obs.dispose();
    super.dispose();
  }

  int get _noites => DateTime.utc(_saida.year, _saida.month, _saida.day).difference(DateTime.utc(_entrada.year, _entrada.month, _entrada.day)).inDays;

  String? _erroDe(Quarto q) => globalReservas.validar(quarto: q, entrada: _entrada, saida: _saida);

  String? get _erro => _quarto == null ? null : (_erroServidor ?? _erroDe(_quarto!));

  bool get _pode => _quarto != null && _erro == null && _nome.text.trim().isNotEmpty && cpfValido(_cpf.text) && !_salvando;

  Future<void> _escolherData({required bool entrada}) async {
    final hoje = soDia(DateTime.now());
    final inicial = entrada ? _entrada : _saida;
    final minimo = entrada ? hoje : _maisDias(_entrada, 1);
    final r = await showDatePicker(
      context: context,
      initialDate: inicial.isBefore(minimo) ? minimo : inicial,
      firstDate: minimo,
      lastDate: _maisDias(hoje, 730),
      helpText: entrada ? 'DATA DE ENTRADA' : 'DATA DE SAÍDA',
    );
    if (r == null) return;
    setState(() {
      _erroServidor = null;
      if (entrada) {
        _entrada = soDia(r);
        if (!_saida.isAfter(_entrada)) _saida = _maisDias(_entrada, 1);
      } else {
        _saida = soDia(r);
      }
    });
  }

  void _mudarNoites(int delta) {
    final novo = _noites + delta;
    if (novo < 1 || novo > 365) return;
    HapticFeedback.selectionClick();
    setState(() {
      _erroServidor = null;
      _saida = _maisDias(_entrada, novo);
    });
  }

  Future<void> _salvar() async {
    if (!_pode) return;
    setState(() {
      _salvando = true;
      _erroServidor = null;
    });
    final q = _quarto!;
    final r = Reserva(
      quartoDbId: q.dbId!,
      quartoNumero: q.id,
      nome: _nome.text.trim(),
      cpf: _cpf.text.trim(),
      telefone: _tel.text.trim(),
      obs: _obs.text.trim(),
      entrada: _entrada,
      saida: _saida,
    );
    final erro = await globalReservas.criar(r, q);
    if (!mounted) return;
    if (erro != null) {
      setState(() {
        _salvando = false;
        _erroServidor = erro;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final quartos = globalGerenciador.listaQuartos;
    final erro = _erro;
    final livres = erro != null && _quarto != null
        ? globalReservas.quartosLivres(quartos, _entrada, _saida).where((q) => q != _quarto).toList()
        : <Quarto>[];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(color: c.border, width: c.bw),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(9)))),
                  const SizedBox(height: 14),
                  Text('Nova reserva', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text)),
                  const SizedBox(height: 4),
                  Text('O app avisa na hora se o quarto já estiver ocupado ou reservado.', style: TextStyle(fontSize: 13, color: c.text2)),
                  const SizedBox(height: 18),

                  _rotulo(c, '1 · Escolha o quarto'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final q in quartos)
                        if (q.dbId != null) _chipQuarto(c, q),
                    ],
                  ),
                  const SizedBox(height: 18),

                  _rotulo(c, '2 · Datas'),
                  Row(
                    children: [
                      Expanded(child: _tileData(c, 'Entrada', _entrada, () => _escolherData(entrada: true))),
                      const SizedBox(width: 10),
                      Expanded(child: _tileData(c, 'Saída', _saida, () => _escolherData(entrada: false))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.border, width: c.bw)),
                    child: Row(
                      children: [
                        _passo(c, Icons.remove_rounded, 'Menos uma noite', () => _mudarNoites(-1)),
                        Expanded(
                          child: Column(
                            children: [
                              Text('$_noites noite${_noites == 1 ? '' : 's'}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text)),
                              if (_quarto != null && _noites > 0)
                                Text('Estimativa: ${moeda(_quarto!.valorDiaria * _noites)}', style: TextStyle(fontSize: 12, color: c.text2)),
                            ],
                          ),
                        ),
                        _passo(c, Icons.add_rounded, 'Mais uma noite', () => _mudarNoites(1)),
                      ],
                    ),
                  ),

                  // Aviso de conflito (ao vivo)
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    alignment: Alignment.topCenter,
                    child: erro == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Semantics(
                              liveRegion: true,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: c.redSoft,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: c.red, width: c.bw),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Emo('⛔', tamanho: 16),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(erro, style: TextStyle(color: c.red, fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.35))),
                                      ],
                                    ),
                                    if (livres.isNotEmpty) ...[
                                      const SizedBox(height: 10),
                                      Text('Livres nesse período:', style: TextStyle(color: c.text2, fontSize: 12, fontWeight: FontWeight.w700)),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          for (final q in livres)
                                            BotaoAnimado(
                                              onTap: () => setState(() {
                                                _quarto = q;
                                                _erroServidor = null;
                                              }),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                                decoration: BoxDecoration(color: c.greenSoft, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.green, width: c.bw)),
                                                child: Text('Quarto ${q.id}', style: TextStyle(color: c.green, fontSize: 12.5, fontWeight: FontWeight.w800)),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ] else if (_quarto != null && _erroServidor == null && quartos.length > 1) ...[
                                      const SizedBox(height: 8),
                                      Text('Nenhum outro quarto livre nesse período. Tente outras datas.', style: TextStyle(color: c.text2, fontSize: 12.5)),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                  ),
                  if (_quarto != null && erro == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        children: [
                          const Emo('✅', tamanho: 15),
                          const SizedBox(width: 8),
                          Text('Quarto ${_quarto!.id} disponível nesse período', style: TextStyle(color: c.green, fontSize: 13, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 18),

                  _rotulo(c, '3 · Hóspede'),
                  campo(context, _nome, 'Nome completo *'),
                  const SizedBox(height: 10),
                  campo(context, _tel, 'Telefone / WhatsApp', tipo: TextInputType.phone, formatadores: [TelefoneInputFormatter()]),
                  const SizedBox(height: 10),
                  campo(context, _cpf, 'CPF *', tipo: TextInputType.number, formatadores: [CpfInputFormatter()]),
                  if (_cpf.text.isNotEmpty && !cpfValido(_cpf.text))
                    Padding(
                      padding: const EdgeInsets.only(top: 6, left: 6),
                      child: Text(
                        _cpf.text.replaceAll(RegExp(r'\D'), '').length < 11 ? 'Digite os 11 números do CPF.' : 'CPF inválido. Confira os números.',
                        style: TextStyle(color: c.red, fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  const SizedBox(height: 10),
                  campo(context, _obs, 'Observações (opcional)'),
                  const SizedBox(height: 20),

                  BotaoAnimado(
                    onTap: _pode ? _salvar : () {
                      if (_quarto == null) {
                        aviso(context, 'Escolha um quarto.', erro: true);
                      } else if (_nome.text.trim().isEmpty) aviso(context, 'Informe o nome do hóspede.', erro: true);
                      else if (!cpfValido(_cpf.text)) aviso(context, 'Informe um CPF válido do hóspede.', erro: true);
                    },
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: _pode ? 1 : 0.45,
                      child: Container(
                        width: double.infinity,
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.brand, borderRadius: BorderRadius.circular(16)),
                        child: _salvando
                            ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: c.onBrand))
                            : Text('Confirmar reserva', style: TextStyle(color: c.onBrand, fontSize: 16, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rotulo(HotelColors c, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.text2)),
      );

  Widget _chipQuarto(HotelColors c, Quarto q) {
    final sel = _quarto == q;
    final problema = _erroDe(q);
    final livre = problema == null;
    final cor = sel ? c.onBrand : (livre ? c.text : c.text3);
    return BotaoAnimado(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() {
          _quarto = q;
          _erroServidor = null;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: sel ? c.brand : (livre ? c.bg : c.redSoft.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: sel ? c.brand : (livre ? c.border : c.red.withValues(alpha: 0.5)), width: sel ? 2 : c.bw),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(q.id, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cor)),
            const SizedBox(height: 1),
            Text(
              livre ? q.tipo : 'indisponível',
              style: TextStyle(fontSize: 10.5, color: sel ? c.onBrand : (livre ? c.text2 : c.red), fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tileData(HotelColors c, String rotulo, DateTime d, VoidCallback onTap) {
    return BotaoAnimado(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.border, width: c.bw)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(rotulo, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.event_rounded, size: 18, color: c.brandDark),
                const SizedBox(width: 6),
                Expanded(child: Text(dataBr(d), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.text))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _passo(HotelColors c, IconData icone, String dica, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: dica,
      child: BotaoAnimado(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: c.brandSoft, borderRadius: BorderRadius.circular(12)),
          child: Icon(icone, color: c.brandDark),
        ),
      ),
    );
  }
}