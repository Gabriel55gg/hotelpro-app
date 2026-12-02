import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';
import 'models/reserva.dart';
import 'screens/planos_sheet.dart';

// =============================================================================
//  MODELO
// =============================================================================
enum CategoriaNotif { hospedagem, reserva, financeiro, quarto, conta }

enum NivelNotif { info, sucesso, alerta, urgente }

extension CategoriaNotifX on CategoriaNotif {
  String get rotulo => switch (this) {
        CategoriaNotif.hospedagem => 'Hospedagem',
        CategoriaNotif.reserva => 'Reservas',
        CategoriaNotif.financeiro => 'Financeiro',
        CategoriaNotif.quarto => 'Quartos',
        CategoriaNotif.conta => 'Conta',
      };

  String get glifo => switch (this) {
        CategoriaNotif.hospedagem => '🧳',
        CategoriaNotif.reserva => '📅',
        CategoriaNotif.financeiro => '💰',
        CategoriaNotif.quarto => '🚪',
        CategoriaNotif.conta => '⭐',
      };
}

class Notificacao {
  final String chave; // identifica a notificação (evita repetir o mesmo aviso)
  final CategoriaNotif categoria;
  final NivelNotif nivel;
  final String titulo;
  final String texto;
  final DateTime data;
  bool lida;
  bool oculta; // "apagada" pela pessoa; fica guardada só para não voltar

  Notificacao({
    required this.chave,
    required this.categoria,
    required this.nivel,
    required this.titulo,
    required this.texto,
    required this.data,
    this.lida = false,
    this.oculta = false,
  });

  Map<String, dynamic> toJson() => {
        'k': chave,
        'c': categoria.index,
        'n': nivel.index,
        't': titulo,
        'x': texto,
        'd': data.toIso8601String(),
        'l': lida,
        'o': oculta,
      };

  factory Notificacao.fromJson(Map<String, dynamic> j) => Notificacao(
        chave: j['k'].toString(),
        categoria: CategoriaNotif.values[(j['c'] as int).clamp(0, CategoriaNotif.values.length - 1)],
        nivel: NivelNotif.values[(j['n'] as int).clamp(0, NivelNotif.values.length - 1)],
        titulo: j['t'].toString(),
        texto: j['x'].toString(),
        data: DateTime.parse(j['d'].toString()),
        lida: j['l'] == true,
        oculta: j['o'] == true,
      );
}

// =============================================================================
//  CENTRAL
// =============================================================================

/// Coloque em MaterialApp(scaffoldMessengerKey: globalMessengerKey) para os
/// avisos aparecerem em cima de qualquer tela.
final GlobalKey<ScaffoldMessengerState> globalMessengerKey = GlobalKey<ScaffoldMessengerState>();

String _ymd(DateTime d) => '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
String _dm(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

class CentralNotificacoes extends ChangeNotifier {
  final List<Notificacao> lista = [];
  String? _empresa;
  Timer? _timer;
  Timer? _debounce;

  List<Notificacao> get visiveis => lista.where((n) => !n.oculta).toList();
  int get naoLidas => lista.where((n) => !n.oculta && !n.lida).length;

  // ───────────────────── CICLO DE VIDA ─────────────────────
  Future<void> iniciar(String empresaId) async {
    parar();
    _empresa = empresaId;
    lista.clear();
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('notif_$empresaId');
      if (raw != null) {
        for (final j in jsonDecode(raw) as List) {
          try {
            lista.add(Notificacao.fromJson(Map<String, dynamic>.from(j as Map)));
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('Erro ao ler notificações: $e');
    }
    final limite = DateTime.now().subtract(const Duration(days: 30));
    lista.removeWhere((n) => n.data.isBefore(limite));
    notifyListeners();

    globalReservas.addListener(agendarVerificacao);
    globalAssinatura.addListener(agendarVerificacao);
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => verificar());
    verificar();
  }

  void parar() {
    _timer?.cancel();
    _debounce?.cancel();
    globalReservas.removeListener(agendarVerificacao);
    globalAssinatura.removeListener(agendarVerificacao);
  }

  /// Ao sair da conta.
  void limpar() {
    parar();
    _empresa = null;
    lista.clear();
    notifyListeners();
  }

  /// Pede uma checagem em instantes (junta várias mudanças seguidas em uma só).
  void agendarVerificacao() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 900), verificar);
  }

  Future<void> _salvar() async {
    final id = _empresa;
    if (id == null) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('notif_$id', jsonEncode(lista.take(150).map((n) => n.toJson()).toList()));
    } catch (e) {
      debugPrint('Erro ao salvar notificações: $e');
    }
  }

  // ───────────────────── REGISTRAR ─────────────────────
  /// Devolve true se criou uma notificação nova (false se já existia).
  bool registrar({
    required String chave,
    required CategoriaNotif categoria,
    required NivelNotif nivel,
    required String titulo,
    required String texto,
  }) {
    if (_empresa == null) return false;
    if (lista.any((n) => n.chave == chave)) return false;
    lista.insert(
      0,
      Notificacao(chave: chave, categoria: categoria, nivel: nivel, titulo: titulo, texto: texto, data: DateTime.now()),
    );
    if (lista.length > 150) lista.removeRange(150, lista.length);
    _salvar();
    notifyListeners();
    return true;
  }

  /// Algo que acabou de acontecer (check-in, gasto...). Sempre cria uma nova.
  void evento(CategoriaNotif categoria, NivelNotif nivel, String titulo, String texto) {
    registrar(
      chave: 'ev:${DateTime.now().microsecondsSinceEpoch}',
      categoria: categoria,
      nivel: nivel,
      titulo: titulo,
      texto: texto,
    );
  }

  void marcarLida(Notificacao n) {
    if (n.lida) return;
    n.lida = true;
    _salvar();
    notifyListeners();
  }

  void marcarTodasLidas() {
    for (final n in lista) {
      n.lida = true;
    }
    _salvar();
    notifyListeners();
  }

  void ocultar(Notificacao n) {
    n.oculta = true;
    n.lida = true;
    _salvar();
    notifyListeners();
  }

  void ocultarTodas() {
    for (final n in lista) {
      n.oculta = true;
      n.lida = true;
    }
    _salvar();
    notifyListeners();
  }

  // ───────────────────── REGRAS AUTOMÁTICAS ─────────────────────
  void verificar() {
    if (_empresa == null) return;
    final novas = <Notificacao>[];

    void aviso({
      required String chave,
      required CategoriaNotif cat,
      required NivelNotif nivel,
      required String titulo,
      required String texto,
    }) {
      if (registrar(chave: chave, categoria: cat, nivel: nivel, titulo: titulo, texto: texto)) {
        novas.add(lista.first);
      }
    }

    final agora = DateTime.now();
    final hoje = soDia(agora);
    final amanha = DateTime(hoje.year, hoje.month, hoje.day + 1);
    final dia = _ymd(hoje);
    final g = globalGerenciador;

    // ───── Reservas ─────
    for (final r in globalReservas.ativas) {
      final id = r.dbId ?? r.hashCode;
      if (r.aguardando && r.entrada == hoje) {
        aviso(
          chave: 'chegada_hoje:$id:$dia',
          cat: CategoriaNotif.reserva,
          nivel: NivelNotif.info,
          titulo: 'Chegada hoje',
          texto: '${r.nome} chega hoje no quarto ${r.quartoNumero} (${r.noites} noite${r.noites == 1 ? '' : 's'}).',
        );
      } else if (r.aguardando && r.entrada == amanha) {
        aviso(
          chave: 'chegada_amanha:$id:$dia',
          cat: CategoriaNotif.reserva,
          nivel: NivelNotif.info,
          titulo: 'Chegada amanhã',
          texto: 'Prepare o quarto ${r.quartoNumero}: ${r.nome} chega amanhã.',
        );
      } else if (r.aguardando && r.entrada.isBefore(hoje)) {
        aviso(
          chave: 'sem_checkin:$id:$dia',
          cat: CategoriaNotif.reserva,
          nivel: NivelNotif.alerta,
          titulo: 'Reserva sem check-in',
          texto: 'A reserva de ${r.nome} (quarto ${r.quartoNumero}) era para ${_dm(r.entrada)} e ainda não teve check-in. Cancele ou faça o check-in.',
        );
      }

      if (r.emEstadia && r.saida == hoje) {
        aviso(
          chave: 'saida_hoje:$id:$dia',
          cat: CategoriaNotif.hospedagem,
          nivel: NivelNotif.info,
          titulo: 'Saída prevista hoje',
          texto: '${r.nome} deve sair hoje do quarto ${r.quartoNumero}.',
        );
      } else if (r.emEstadia && r.saida.isBefore(hoje)) {
        aviso(
          chave: 'estadia_passou:$id:$dia',
          cat: CategoriaNotif.hospedagem,
          nivel: NivelNotif.alerta,
          titulo: 'Estadia passou da data',
          texto: '${r.nome} deveria ter saído do quarto ${r.quartoNumero} em ${_dm(r.saida)}.',
        );
      }
    }

    // ───── Quartos e hóspedes ─────
    final total = g.listaQuartos.length;
    final ocupados = g.listaQuartos.where((q) => q.status == 'Ocupado').toList();
    if (total > 0) {
      final taxa = ocupados.length / total;
      if (ocupados.length == total) {
        aviso(
          chave: 'lotada:$dia',
          cat: CategoriaNotif.quarto,
          nivel: NivelNotif.sucesso,
          titulo: 'Pousada lotada!',
          texto: 'Todos os $total quartos estão ocupados hoje.',
        );
      } else if (taxa >= 0.8) {
        aviso(
          chave: 'alta_ocupacao:$dia',
          cat: CategoriaNotif.quarto,
          nivel: NivelNotif.sucesso,
          titulo: 'Ocupação alta',
          texto: '${(taxa * 100).round()}% dos quartos ocupados. Restam ${total - ocupados.length}.',
        );
      } else if (ocupados.isEmpty && agora.hour >= 14) {
        aviso(
          chave: 'vazia:$dia',
          cat: CategoriaNotif.quarto,
          nivel: NivelNotif.info,
          titulo: 'Nenhum hóspede hoje',
          texto: 'Todos os quartos estão livres. Que tal divulgar uma promoção?',
        );
      }
    }
    for (final q in ocupados) {
      final entrada = q.dataEntrada;
      if (entrada == null) continue;
      final dias = hoje.difference(soDia(entrada)).inDays;
      for (final marco in const [7, 15, 30]) {
        if (dias >= marco && dias < marco + 3) {
          aviso(
            chave: 'estadia_longa:${q.id}:${_ymd(entrada)}:$marco',
            cat: CategoriaNotif.hospedagem,
            nivel: NivelNotif.info,
            titulo: 'Estadia longa',
            texto: '${q.hospedePrincipal ?? 'Hóspede'} está há $dias dias no quarto ${q.id}.',
          );
        }
      }
    }

    // ───── Financeiro ─────
    final entradas = g.getTotalEntradasMesAtual();
    final saidas = g.getTotalSaidasMesAtual();
    final lucro = entradas - saidas;
    final caixa = g.historicoCaixa.fold<double>(0, (s, t) => s + (t.tipo == 'Entrada' ? t.valor : -t.valor));

    if (caixa < 0) {
      aviso(
        chave: 'caixa_negativo:$dia',
        cat: CategoriaNotif.financeiro,
        nivel: NivelNotif.urgente,
        titulo: 'Caixa negativo',
        texto: 'Seu caixa acumulado está em ${moeda(caixa)}. Os gastos superam tudo o que entrou.',
      );
    }
    if (entradas > 0 && saidas > entradas) {
      aviso(
        chave: 'lucro_negativo:${agora.year}${agora.month}:$dia',
        cat: CategoriaNotif.financeiro,
        nivel: NivelNotif.alerta,
        titulo: 'Mês no prejuízo',
        texto: 'Os gastos do mês (${moeda(saidas)}) passaram das entradas (${moeda(entradas)}).',
      );
    } else if (entradas > 0 && saidas / entradas >= 0.8) {
      aviso(
        chave: 'gastos_altos:${agora.year}${agora.month}',
        cat: CategoriaNotif.financeiro,
        nivel: NivelNotif.alerta,
        titulo: 'Gastos altos',
        texto: 'Os gastos já são ${(saidas / entradas * 100).round()}% das entradas deste mês.',
      );
    }

    final entradasHoje = g.historicoCaixa
        .where((t) => t.tipo == 'Entrada' && soDia(t.data) == hoje)
        .fold<double>(0, (s, t) => s + t.valor);
    if (agora.hour >= 18 && entradasHoje > 0) {
      aviso(
        chave: 'resumo_dia:$dia',
        cat: CategoriaNotif.financeiro,
        nivel: NivelNotif.sucesso,
        titulo: 'Resumo do dia',
        texto: 'Hoje entraram ${moeda(entradasHoje)} no caixa.',
      );
    }

    if (agora.day <= 3) {
      final mesAnt = DateTime(agora.year, agora.month - 1);
      double soma(String tipo) => g.historicoCaixa
          .where((t) => t.tipo == tipo && t.data.year == mesAnt.year && t.data.month == mesAnt.month)
          .fold(0.0, (s, t) => s + t.valor);
      final e = soma('Entrada'), s = soma('Saída');
      if (e > 0 || s > 0) {
        aviso(
          chave: 'resumo_mes:${mesAnt.year}${mesAnt.month}',
          cat: CategoriaNotif.financeiro,
          nivel: e - s >= 0 ? NivelNotif.sucesso : NivelNotif.alerta,
          titulo: 'Fechamento do mês passado',
          texto: 'Entradas ${moeda(e)}, gastos ${moeda(s)}: ${e - s >= 0 ? 'lucro' : 'prejuízo'} de ${moeda((e - s).abs())}.',
        );
      }
    }

    // ───── Conta / assinatura ─────
    final ass = globalAssinatura.value;
    switch (ass.status) {
      case StatusAssinatura.teste:
        if (ass.diasRestantes <= 5) {
          aviso(
            chave: 'teste_acabando:${ass.diasRestantes}:$dia',
            cat: CategoriaNotif.conta,
            nivel: ass.diasRestantes <= 1 ? NivelNotif.urgente : NivelNotif.alerta,
            titulo: ass.diasRestantes <= 1 ? 'Seu teste grátis acaba hoje' : 'Seu teste grátis está acabando',
            texto: ass.diasRestantes <= 1
                ? 'Assine para não perder o acesso à agenda, aos quartos e ao caixa.'
                : 'Faltam ${ass.diasRestantes} dias de teste grátis. Escolha um plano para continuar.',
          );
        }
      case StatusAssinatura.expirado:
        aviso(
          chave: 'teste_expirou:$dia',
          cat: CategoriaNotif.conta,
          nivel: NivelNotif.urgente,
          titulo: 'Teste grátis encerrado',
          texto: 'Assine o plano mensal ou anual para continuar usando o HotelPro.',
        );
      case StatusAssinatura.assinante:
        if (ass.diasRestantes <= 7 && ass.diasRestantes >= 0 && ass.diasRestantes < 3000) {
          aviso(
            chave: 'plano_vencendo:$dia',
            cat: CategoriaNotif.conta,
            nivel: NivelNotif.alerta,
            titulo: 'Sua assinatura vence em breve',
            texto: 'Faltam ${ass.diasRestantes} dia(s) para renovar o plano.',
          );
        }
      case StatusAssinatura.semPlano:
        break;
    }

    _mostrarAvisos(novas);
  }

  // ───────────────────── AVISO FLUTUANTE ─────────────────────
  void _mostrarAvisos(List<Notificacao> novas) {
    if (novas.isEmpty) return;
    final msg = globalMessengerKey.currentState;
    if (msg == null) return;
    // os mais importantes primeiro; no máximo 2 por rodada para não encher a tela
    final ordenadas = [...novas]..sort((a, b) => b.nivel.index.compareTo(a.nivel.index));
    final mostrar = ordenadas.take(2).toList();
    msg.clearSnackBars();
    HapticFeedback.mediumImpact();
    msg.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF132235),
        duration: const Duration(seconds: 6),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 90),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: _corFixa(mostrar.first.nivel), width: 1.5),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final n in mostrar)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.categoria.glifo, style: const TextStyle(fontSize: 18)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(n.titulo, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                          Text(n.texto, style: const TextStyle(color: Color(0xFFA6B4C6), fontSize: 12.5, height: 1.3)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (novas.length > mostrar.length)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('+ ${novas.length - mostrar.length} aviso(s) no sino', style: const TextStyle(color: Color(0xFF6EA8F0), fontSize: 12, fontWeight: FontWeight.w700)),
              ),
          ],
        ),
      ),
    );
  }

  static Color _corFixa(NivelNotif n) => switch (n) {
        NivelNotif.info => const Color(0xFF6EA8F0),
        NivelNotif.sucesso => const Color(0xFF3DBE8B),
        NivelNotif.alerta => const Color(0xFFF59E0B),
        NivelNotif.urgente => const Color(0xFFFF6B6B),
      };
}

final CentralNotificacoes globalNotificacoes = CentralNotificacoes();

// =============================================================================
//  SINO (botão com contador)
// =============================================================================
class SinoNotificacoes extends StatelessWidget {
  const SinoNotificacoes({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListenableBuilder(
      listenable: globalNotificacoes,
      builder: (_, __) {
        final n = globalNotificacoes.naoLidas;
        return Semantics(
          button: true,
          label: n == 0 ? 'Notificações' : 'Notificações, $n não lida${n == 1 ? '' : 's'}',
          child: BotaoAnimado(
            onTap: () => abrirNotificacoes(context),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(13), border: Border.all(color: c.border, width: c.bw)),
                    child: Icon(n > 0 ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 22, color: n > 0 ? c.brand : c.text),
                  ),
                  if (n > 0)
                    Positioned(
                      top: -5,
                      right: -5,
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(n),
                        tween: Tween(begin: 0.4, end: 1),
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.elasticOut,
                        builder: (_, v, child) => Transform.scale(scale: v, child: child),
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.red, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.bg, width: 2)),
                          child: Text(n > 99 ? '99+' : '$n', style: TextStyle(color: textoSobre(c.red), fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

void abrirNotificacoes(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _FolhaNotificacoes(),
  );
}

// =============================================================================
//  LISTA
// =============================================================================
class _FolhaNotificacoes extends StatefulWidget {
  const _FolhaNotificacoes();

  @override
  State<_FolhaNotificacoes> createState() => _FolhaNotificacoesState();
}

class _FolhaNotificacoesState extends State<_FolhaNotificacoes> {
  CategoriaNotif? _filtro;

  Color _cor(HotelColors c, NivelNotif n) => switch (n) {
        NivelNotif.info => c.brand,
        NivelNotif.sucesso => c.green,
        NivelNotif.alerta => kAmarelo,
        NivelNotif.urgente => c.red,
      };

  String _quando(DateTime d) {
    final dif = DateTime.now().difference(d);
    if (dif.inMinutes < 1) return 'agora';
    if (dif.inMinutes < 60) return 'há ${dif.inMinutes} min';
    if (dif.inHours < 24) return 'há ${dif.inHours} h';
    if (dif.inDays == 1) return 'ontem';
    return 'há ${dif.inDays} dias';
  }

  String _grupo(DateTime d) {
    final hoje = soDia(DateTime.now());
    final dia = soDia(d);
    if (dia == hoje) return 'Hoje';
    if (dia == DateTime(hoje.year, hoje.month, hoje.day - 1)) return 'Ontem';
    return 'Anteriores';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            decoration: BoxDecoration(
              color: c.bg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(color: c.border, width: c.bw),
            ),
            child: ListenableBuilder(
              listenable: globalNotificacoes,
              builder: (context, _) {
                final todas = globalNotificacoes.visiveis;
                final lista = _filtro == null ? todas : todas.where((n) => n.categoria == _filtro).toList();
                final itens = <Object>[];
                String? ultimo;
                for (final n in lista) {
                  final g = _grupo(n.data);
                  if (g != ultimo) {
                    itens.add(g);
                    ultimo = g;
                  }
                  itens.add(n);
                }

                return Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(width: 44, height: 5, decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(9))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Notificações', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: c.text, letterSpacing: -0.3)),
                                Text(
                                  globalNotificacoes.naoLidas == 0 ? 'Tudo em dia' : '${globalNotificacoes.naoLidas} não lida(s)',
                                  style: TextStyle(fontSize: 13, color: c.text2),
                                ),
                              ],
                            ),
                          ),
                          if (todas.isNotEmpty)
                            PopupMenuButton<String>(
                              tooltip: 'Mais opções',
                              icon: Icon(Icons.more_vert_rounded, color: c.text2),
                              color: c.surface,
                              onSelected: (v) {
                                if (v == 'lidas') globalNotificacoes.marcarTodasLidas();
                                if (v == 'limpar') globalNotificacoes.ocultarTodas();
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(value: 'lidas', child: Text('Marcar todas como lidas', style: TextStyle(color: c.text))),
                                PopupMenuItem(value: 'limpar', child: Text('Limpar tudo', style: TextStyle(color: c.red))),
                              ],
                            ),
                          IconButton(
                            tooltip: 'Fechar',
                            onPressed: () => Navigator.pop(context),
                            icon: Icon(Icons.close_rounded, color: c.text2),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 46,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          _chip(c, 'Todas', _filtro == null, () => setState(() => _filtro = null)),
                          for (final cat in CategoriaNotif.values)
                            _chip(c, '${cat.glifo} ${cat.rotulo}', _filtro == cat, () => setState(() => _filtro = cat)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: itens.isEmpty
                          ? ListView(
                              controller: scroll,
                              children: [
                                const SizedBox(height: 40),
                                estadoVazio(context, '🔔', 'Nada por aqui', 'Os avisos de chegadas, saídas, caixa e reservas aparecem aqui.'),
                              ],
                            )
                          : ListView.builder(
                              controller: scroll,
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                              itemCount: itens.length,
                              itemBuilder: (_, i) {
                                final it = itens[i];
                                if (it is String) {
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 12, bottom: 6, left: 4),
                                    child: Text(it.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: c.text2)),
                                  );
                                }
                                return _cartao(c, it as Notificacao);
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(HotelColors c, String texto, bool ativo, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
      child: BotaoAnimado(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: ativo ? c.brand : c.surface,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: ativo ? c.brand : c.border, width: c.bw),
          ),
          child: Text(texto, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ativo ? c.onBrand : c.text2)),
        ),
      ),
    );
  }

  Widget _cartao(HotelColors c, Notificacao n) {
    final cor = _cor(c, n.nivel);
    return Dismissible(
      key: ValueKey(n.chave),
      direction: DismissDirection.horizontal,
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(color: c.redSoft, borderRadius: BorderRadius.circular(18)),
        child: Icon(Icons.delete_outline_rounded, color: c.red),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(color: c.redSoft, borderRadius: BorderRadius.circular(18)),
        child: Icon(Icons.delete_outline_rounded, color: c.red),
      ),
      onDismissed: (_) => globalNotificacoes.ocultar(n),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: BotaoAnimado(
          onTap: () => globalNotificacoes.marcarLida(n),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: n.lida ? c.surface : cor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: n.lida ? c.border : cor, width: n.lida ? c.bw : 1.5),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: cor.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(13)),
                  child: Emo(n.categoria.glifo, tamanho: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(n.titulo, style: TextStyle(fontSize: 14.5, fontWeight: n.lida ? FontWeight.w700 : FontWeight.w800, color: c.text)),
                          ),
                          if (!n.lida) Container(width: 9, height: 9, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(n.texto, style: TextStyle(fontSize: 13, color: c.text2, height: 1.35)),
                      const SizedBox(height: 6),
                      Text('${n.categoria.rotulo} · ${_quando(n.data)}', style: TextStyle(fontSize: 11.5, color: c.text3, fontWeight: FontWeight.w600)),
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
}
