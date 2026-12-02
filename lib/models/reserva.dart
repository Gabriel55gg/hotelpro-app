import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../notificacoes.dart';
import 'quartos.dart';

/// Zera a hora: só importa o dia.
DateTime soDia(DateTime d) => DateTime(d.year, d.month, d.day);

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Valida CPF pelos dígitos verificadores (aceita com ou sem pontos e traço).
bool cpfValido(String texto) {
  final d = texto.replaceAll(RegExp(r'\D'), '');
  if (d.length != 11 || RegExp(r'^(\d)\1{10}$').hasMatch(d)) return false;
  int digito(int n) {
    var soma = 0;
    for (var i = 0; i < n; i++) {
      soma += int.parse(d[i]) * (n + 1 - i);
    }
    final r = (soma * 10) % 11;
    return r == 10 ? 0 : r;
  }

  return digito(9) == int.parse(d[9]) && digito(10) == int.parse(d[10]);
}

/// Transforma o erro técnico em uma frase que explica o que fazer.
String mensagemErroReserva(Object e) {
  if (e is PostgrestException) {
    final cod = e.code ?? '';
    final msg = e.message;
    final baixo = msg.toLowerCase();
    if (cod == '42703' || cod == 'PGRST204') {
      return 'Falta uma coluna na tabela de reservas ($msg). Rode de novo o arquivo supabase_agenda_assinatura.sql no SQL Editor do Supabase e tente outra vez.';
    }
    if (cod == 'PGRST205' || cod == '42P01' || baixo.contains('schema cache') || baixo.contains('does not exist')) {
      return 'A tabela de reservas ainda não existe no Supabase. Abra o SQL Editor, cole o arquivo supabase_agenda_assinatura.sql e clique em Run.';
    }
    if (cod == '42501' || baixo.contains('row-level security') || baixo.contains('permission denied')) {
      return 'O Supabase bloqueou o salvamento (permissão). Rode de novo o arquivo supabase_agenda_assinatura.sql e confira se o e-mail do login é o mesmo da tabela empresas.';
    }
    if (cod == '23503') return 'Quarto ou pousada não encontrados no banco. Saia e entre de novo no app e tente outra vez.';
    if (cod == '23514') {
      if (baixo.contains('reservas_datas_ok')) return 'Datas inválidas: a saída precisa ser depois da entrada.';
      return 'O banco recusou por uma regra da tabela ($msg). Rode de novo o arquivo supabase_agenda_assinatura.sql no SQL Editor, ele remove regras antigas.';
    }
    if (cod == '23502') return 'Uma coluna obrigatória ficou sem valor ($msg). Rode de novo o arquivo supabase_agenda_assinatura.sql no SQL Editor.';
    if (cod == '23505') return 'Já existe um registro igual no banco ($msg).';
    return 'O banco recusou a reserva (código $cod): $msg';
  }
  final t = e.toString();
  if (t.contains('SocketException') || t.contains('ClientException') || t.contains('Failed host lookup') || t.contains('TimeoutException')) {
    return 'Sem conexão com a internet. Verifique o Wi-Fi e tente de novo.';
  }
  return 'Erro inesperado ao salvar: $t';
}

String _dm(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

class Reserva {
  int? dbId;
  final int quartoDbId;
  String quartoNumero;
  String nome;
  String cpf;
  String telefone;
  String obs;
  DateTime entrada;
  DateTime saida;
  String status; // Ativa (aguardando) | Em estadia | Concluída | Cancelada

  Reserva({
    this.dbId,
    required this.quartoDbId,
    required this.quartoNumero,
    required this.nome,
    this.cpf = '',
    this.telefone = '',
    this.obs = '',
    required this.entrada,
    required this.saida,
    this.status = 'Ativa',
  });

  factory Reserva.fromMap(Map<String, dynamic> m) => Reserva(
        dbId: (m['id'] as num).toInt(),
        quartoDbId: (m['quarto_id'] as num).toInt(),
        quartoNumero: (m['quarto_numero'] ?? '').toString(),
        nome: (m['hospede_nome'] ?? '').toString(),
        cpf: (m['cpf'] ?? '').toString(),
        telefone: (m['telefone'] ?? '').toString(),
        obs: (m['observacao'] ?? '').toString(),
        entrada: soDia(DateTime.parse(m['data_entrada'].toString())),
        saida: soDia(DateTime.parse(m['data_saida'].toString())),
        status: (m['status'] ?? 'Ativa').toString(),
      );

  Map<String, dynamic> toMap(String empresaId) => {
        'empresa_id': empresaId,
        'quarto_id': quartoDbId,
        'quarto_numero': quartoNumero,
        'hospede_nome': nome,
        'cpf': cpf,
        'telefone': telefone,
        'observacao': obs,
        'data_entrada': _iso(entrada),
        'data_saida': _iso(saida),
        'status': status,
      };

  /// Ocupa o quarto no calendário (aguardando chegada ou já hospedado).
  bool get ativa => status == 'Ativa' || status == 'Em estadia';
  bool get aguardando => status == 'Ativa';
  bool get emEstadia => status == 'Em estadia';

  int get noites => DateTime.utc(saida.year, saida.month, saida.day)
      .difference(DateTime.utc(entrada.year, entrada.month, entrada.day))
      .inDays;

  /// A noite do dia [d] pertence a esta reserva? (a data de saída fica livre)
  bool ocupa(DateTime d) {
    final x = soDia(d);
    return !x.isBefore(entrada) && x.isBefore(saida);
  }

  bool sobrepoe(DateTime e, DateTime s) => entrada.isBefore(s) && e.isBefore(saida);

  String get periodo => '${_dm(entrada)} → ${_dm(saida)}';
}

/// Cuida de carregar, validar e salvar as reservas da pousada.
/// Use sempre a instância [globalReservas].
class GerenciadorReservas extends ChangeNotifier {
  String? empresaId;
  String? ultimoErro;
  final List<Reserva> lista = [];

  SupabaseClient get _db => Supabase.instance.client;
  RealtimeChannel? _canal;

  // ───────────────────── CARREGAR ─────────────────────
  Future<void> iniciar(String idDaPousada) async {
    empresaId = idDaPousada;
    ultimoErro = null;
    try {
      final r = await _db
          .from('reservas')
          .select()
          .eq('empresa_id', idDaPousada)
          .order('data_entrada', ascending: true);
      lista
        ..clear()
        ..addAll((r as List).map((m) => Reserva.fromMap(Map<String, dynamic>.from(m as Map))));
    } catch (e) {
      ultimoErro = e.toString();
      debugPrint('Erro ao carregar reservas: $e');
    }
    notifyListeners();
  }

  /// Atualiza as telas sozinho quando outro aparelho mexe nas reservas.
  void escutar() {
    final id = empresaId;
    if (id == null) return;
    parar();
    _canal = _db
        .channel('reservas-$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'reservas',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'empresa_id', value: id),
          callback: (_) => iniciar(id),
        )
      ..subscribe();
  }

  void parar() {
    final c = _canal;
    if (c != null) _db.removeChannel(c);
    _canal = null;
  }

  /// Chame ao sair da conta.
  void limpar() {
    parar();
    empresaId = null;
    lista.clear();
    notifyListeners();
  }

  // ───────────────────── CONSULTAS ─────────────────────
  List<Reserva> get ativas => lista.where((r) => r.ativa).toList();

  List<Reserva> ocupandoDia(DateTime d) => ativas.where((r) => r.ocupa(d)).toList();
  List<Reserva> chegadasDia(DateTime d) => ativas.where((r) => r.entrada == soDia(d)).toList();
  List<Reserva> saidasDia(DateTime d) => ativas.where((r) => r.saida == soDia(d)).toList();

  /// Próximas chegadas a partir de hoje (para mostrar no início do app).
  List<Reserva> proximasChegadas({int limite = 5}) {
    final hoje = soDia(DateTime.now());
    final l = ativas.where((r) => !r.entrada.isBefore(hoje)).toList()
      ..sort((a, b) => a.entrada.compareTo(b.entrada));
    return l.take(limite).toList();
  }

  // ───────────────────── REGRA ANTI-CONFLITO ─────────────────────

  /// Outra reserva ATIVA do mesmo quarto que bate com o período, ou null.
  Reserva? conflito({
    required int quartoDbId,
    required DateTime entrada,
    required DateTime saida,
    int? ignorarId,
  }) {
    final e = soDia(entrada), s = soDia(saida);
    for (final r in ativas) {
      if (r.quartoDbId != quartoDbId) continue;
      if (ignorarId != null && r.dbId == ignorarId) continue;
      if (r.sobrepoe(e, s)) return r;
    }
    return null;
  }

  /// Devolve o texto do problema, ou null se pode reservar.
  String? validar({
    required Quarto quarto,
    required DateTime entrada,
    required DateTime saida,
    int? ignorarId,
  }) {
    final e = soDia(entrada), s = soDia(saida);
    final hoje = soDia(DateTime.now());

    if (!s.isAfter(e)) return 'A saída precisa ser depois da entrada.';
    if (e.isBefore(hoje)) return 'A entrada não pode ser em uma data que já passou.';
    if (quarto.dbId == null) {
      return 'O quarto ${quarto.id} ainda está sendo salvo. Tente de novo em alguns segundos.';
    }

    // Quem está hospedado agora bloqueia reservas que começam hoje.
    if (quarto.status == 'Ocupado' && !e.isAfter(hoje)) {
      final quem = (quarto.hospedePrincipal ?? '').trim();
      return 'O quarto ${quarto.id} está ocupado agora${quem.isEmpty ? '' : ' por $quem'}. '
          'Escolha outro quarto ou uma data depois da saída.';
    }

    final c = conflito(quartoDbId: quarto.dbId!, entrada: e, saida: s, ignorarId: ignorarId);
    if (c != null) {
      return 'O quarto ${quarto.id} já está reservado para ${c.nome} (${c.periodo}).';
    }
    return null;
  }

  /// Quartos que aceitam esse período (para sugerir alternativas).
  List<Quarto> quartosLivres(List<Quarto> todos, DateTime entrada, DateTime saida) =>
      todos.where((q) => validar(quarto: q, entrada: entrada, saida: saida) == null).toList();

  // ───────────────────── SALVAR ─────────────────────

  /// Devolve null se salvou, ou o texto do erro.
  Future<String?> criar(Reserva r, Quarto quarto) async {
    final erro = validar(quarto: quarto, entrada: r.entrada, saida: r.saida);
    if (erro != null) return erro;
    final emp = empresaId;
    if (emp == null) return 'Sua pousada ainda não foi carregada. Tente de novo.';

    try {
      final row = await _db.from('reservas').insert(r.toMap(emp)).select('id').single();
      r.dbId = (row['id'] as num).toInt();
      lista.add(r);
      lista.sort((a, b) => a.entrada.compareTo(b.entrada));
      notifyListeners();
      globalNotificacoes.evento(
        CategoriaNotif.reserva,
        NivelNotif.sucesso,
        'Reserva criada',
        '${r.nome} · quarto ${r.quartoNumero} · ${r.periodo} (${r.noites} noite${r.noites == 1 ? '' : 's'}).',
      );
      return null;
    } on PostgrestException catch (e) {
      // 23P01 = a trava do banco barrou (alguém reservou ao mesmo tempo)
      if (e.code == '23P01') {
        await iniciar(emp);
        return 'Acabaram de reservar esse quarto nesse período. Escolha outro.';
      }
      debugPrint('Erro ao criar reserva: ${e.code} ${e.message} ${e.details} ${e.hint}');
      return mensagemErroReserva(e);
    } catch (e) {
      debugPrint('Erro ao criar reserva: $e');
      return mensagemErroReserva(e);
    }
  }

  Future<void> _mudarStatus(Reserva r, String novo) async {
    final antigo = r.status;
    r.status = novo;
    notifyListeners();
    if (r.dbId == null) return;
    try {
      await _db.from('reservas').update({'status': novo}).eq('id', r.dbId!);
    } catch (e) {
      r.status = antigo;
      notifyListeners();
      ultimoErro = e.toString();
      debugPrint('Erro ao atualizar reserva: $e');
    }
  }

  Future<void> cancelar(Reserva r) async {
    await _mudarStatus(r, 'Cancelada');
    globalNotificacoes.evento(
      CategoriaNotif.reserva,
      NivelNotif.alerta,
      'Reserva cancelada',
      'A reserva de ${r.nome} (quarto ${r.quartoNumero}, ${r.periodo}) foi cancelada.',
    );
  }
  Future<void> concluir(Reserva r) => _mudarStatus(r, 'Concluída');

  /// Check-in feito: a reserva continua bloqueando o quarto até a saída.
  Future<void> marcarEmEstadia(Reserva r) => _mudarStatus(r, 'Em estadia');

  /// Chame no check-out: libera o quarto para novas reservas mesmo que o
  /// hóspede tenha saído antes da data prevista.
  void liberarQuarto(int? quartoDbId) {
    if (quartoDbId == null) return;
    for (final r in lista.where((r) => r.quartoDbId == quartoDbId && r.emEstadia).toList()) {
      concluir(r);
    }
  }
}

final GerenciadorReservas globalReservas = GerenciadorReservas();