import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../formatadores.dart';
import '../main.dart';
import '../models/quartos.dart';
import '../models/reserva.dart' show cpfValido;

/// Tela com todas as informações de um hóspede do histórico.
/// Permite editar nome, CPF e telefone e mostra a estadia atual (se houver).
class HospedeDetalheScreen extends StatefulWidget {
  final String cpf;
  final String nome;
  const HospedeDetalheScreen({super.key, required this.cpf, required this.nome});

  @override
  State<HospedeDetalheScreen> createState() => _HospedeDetalheScreenState();
}

class _HospedeDetalheScreenState extends State<HospedeDetalheScreen> {
  // Guardamos CPF e nome (e não o objeto) porque os dados são recarregados
  // do banco em tempo real e o objeto muda; assim sempre achamos o hóspede.
  late String _cpf = widget.cpf;
  late String _nome = widget.nome;

  ClienteHistorico? get _cliente {
    for (final c in globalGerenciador.historicoClientes) {
      if (c.cpf == _cpf && (_cpf.isNotEmpty || c.nome == _nome)) return c;
    }
    return null;
  }

  Quarto? get _quartoAtual {
    for (final q in globalGerenciador.listaQuartos) {
      if (q.status != 'Ocupado') continue;
      if (_cpf.isNotEmpty && q.cpf == _cpf) return q;
      if (_cpf.isEmpty && q.hospedePrincipal == _nome) return q;
    }
    return null;
  }

  Future<void> _editar(ClienteHistorico cli) async {
    final c = context.c;
    final nomeC = TextEditingController(text: cli.nome);
    final cpfC = TextEditingController(text: cli.cpf);
    final telC = TextEditingController(text: cli.telefone);
    final erro = ValueNotifier<String?>(null);

    await mostrarDialogo(
      context,
      titulo: 'Editar hóspede',
      conteudo: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          campo(context, nomeC, 'Nome completo *', formatadores: const [NomeInputFormatter()], capitalizacao: TextCapitalization.words),
          const SizedBox(height: 12),
          campo(context, cpfC, 'CPF', tipo: TextInputType.number, formatadores: [CpfInputFormatter()]),
          const SizedBox(height: 12),
          campo(context, telC, 'Telefone', tipo: TextInputType.phone, formatadores: [TelefoneInputFormatter()]),
          erroNoDialogo(context, erro),
        ],
      ),
      acoes: [
        botaoCancelar(context),
        BotaoSolido(
          label: 'Salvar',
          color: c.brand,
          onTap: () {
            final nome = nomeC.text.trim();
            final cpf = cpfC.text.trim();
            final tel = telC.text.trim();
            if (!nomeValido(nome)) {
              erro.value = 'Informe o nome completo (só letras, mínimo 3).';
              return;
            }
            // Hóspedes antigos sem CPF podem continuar sem; quem tem CPF precisa manter um válido.
            if ((cpf.isNotEmpty || cli.cpf.isNotEmpty) && !cpfValido(cpf)) {
              erro.value = cpf.isEmpty ? 'O CPF não pode ser apagado.' : 'CPF inválido. Confira os números.';
              return;
            }
            if (tel.isNotEmpty && !telefoneValido(tel)) {
              erro.value = 'Telefone inválido. Digite o DDD e o número.';
              return;
            }
            final msg = globalGerenciador.editarCliente(
              cpfAntigo: cli.cpf,
              nomeAntigo: cli.nome,
              nome: nome,
              cpf: cpf,
              telefone: tel,
            );
            if (msg != null) {
              erro.value = msg;
              return;
            }
            _cpf = cpf;
            _nome = nome;
            Navigator.pop(context);
            setState(() {});
            aviso(context, 'Dados atualizados');
          },
        ),
      ],
    );
  }

  Widget _cabecalho(ClienteHistorico? cli) {
    final c = context.c;
    return Row(
      children: [
        BotaoAnimado(
          onTap: () => Navigator.pop(context),
          child: Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border, width: c.bw),
            ),
            child: Icon(Icons.arrow_back_rounded, color: c.text, size: 20),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text('Hóspede', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: c.text)),
        ),
        if (cli != null)
          BotaoIcone(glifo: '✏️', rotulo: 'Editar hóspede', bg: c.brandSoft, onTap: () => _editar(cli)),
      ],
    );
  }

  Widget _linha(String rotulo, String valor, {VoidCallback? aoCopiar}) {
    final c = context.c;
    final vazio = valor.trim().isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(rotulo, style: TextStyle(fontSize: 13, color: c.text2)),
          ),
          Expanded(
            child: Text(
              vazio ? 'Não informado' : valor,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: vazio ? c.text3 : c.text,
              ),
            ),
          ),
          if (aoCopiar != null && !vazio)
            GestureDetector(
              onTap: aoCopiar,
              child: Icon(Icons.copy_rounded, size: 18, color: c.text2),
            ),
        ],
      ),
    );
  }

  Widget _titulo(String t) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        t.toUpperCase(),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: c.text2),
      ),
    );
  }

  void _copiar(String texto, String msg) {
    Clipboard.setData(ClipboardData(text: texto));
    aviso(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final cli = _cliente;
    final q = _quartoAtual;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: cli == null
              ? Column(
                  children: [
                    _cabecalho(null),
                    Expanded(
                      child: estadoVazio(context, '👤', 'Hóspede não encontrado', 'Ele pode ter sido removido ou o CPF mudou.'),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    _cabecalho(cli),
                    const SizedBox(height: 20),
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.brandSoft,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.brand, width: c.bw + 1),
                        ),
                        child: Text(
                          cli.nome.trim().isEmpty ? '?' : cli.nome.trim()[0].toUpperCase(),
                          style: TextStyle(color: c.brandDark, fontWeight: FontWeight.w800, fontSize: 34),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      cli.nome,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: c.text),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: q != null
                          ? Selo(texto: 'Hospedado · Quarto ${q.id}', cor: c.green, fundo: c.greenSoft)
                          : Selo(
                              texto: cli.ultimaEstada.isEmpty ? 'Sem estada registrada' : 'Última estada: ${cli.ultimaEstada}',
                              cor: c.text2,
                              fundo: c.brandSoft,
                            ),
                    ),
                    const SizedBox(height: 18),
                    if (cli.telefone.trim().isNotEmpty)
                      Row(
                        children: [
                          Expanded(
                            child: BotaoSolido(
                              label: 'Copiar telefone',
                              glifo: '📋',
                              color: c.brandSoft,
                              onTap: () => _copiar(cli.telefone, 'Telefone copiado'),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 18),
                    HCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _titulo('Dados pessoais'),
                          _linha('Nome', cli.nome),
                          Divider(height: 1, color: c.borderSoft),
                          _linha('CPF', cli.cpf, aoCopiar: () => _copiar(cli.cpf, 'CPF copiado')),
                          Divider(height: 1, color: c.borderSoft),
                          _linha('Telefone', cli.telefone, aoCopiar: () => _copiar(cli.telefone, 'Telefone copiado')),
                          Divider(height: 1, color: c.borderSoft),
                          _linha('Última estada', cli.ultimaEstada),
                        ],
                      ),
                    ),
                    if (q != null) ...[
                      const SizedBox(height: 14),
                      HCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _titulo('Estadia atual'),
                            _linha('Quarto', '${q.id} · ${q.tipo}'),
                            Divider(height: 1, color: c.borderSoft),
                            _linha('Entrada', q.entradaFormatada),
                            Divider(height: 1, color: c.borderSoft),
                            _linha('Diária', moeda(q.valorDiaria)),
                            Divider(height: 1, color: c.borderSoft),
                            _linha('Total até agora', moeda(q.calcularValorTotal())),
                            Divider(height: 1, color: c.borderSoft),
                            _linha('Veículo', q.placaVeiculo ?? ''),
                          ],
                        ),
                      ),
                      if (q.acompanhantes.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        HCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _titulo('Acompanhantes (${q.acompanhantes.length})'),
                              for (final a in q.acompanhantes) ...[
                                _linha('Nome', a.nome),
                                _linha('CPF', a.cpf),
                                _linha('Telefone', a.telefone),
                                if (a != q.acompanhantes.last) Divider(height: 14, color: c.border),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}