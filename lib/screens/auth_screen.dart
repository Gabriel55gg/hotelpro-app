import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase, AuthException, OtpType, UserAttributes;

import '../main.dart' show TelefoneInputFormatter;
import 'auth_visual.dart';
import 'termos_sheet.dart';

/// Fica true enquanto o usuário redefine a senha (o main.dart não deve
/// jogá-lo para dentro do app antes de ele digitar a senha nova).
final ValueNotifier<bool> kRecuperandoSenha = ValueNotifier<bool>(false);

/// Tela única de entrada: abas "Entrar" e "Criar conta".
/// Substitui a LoginScreen no main.dart.
class AuthScreen extends StatefulWidget {
  /// Chamado quando entrou (login ou cadastro já logado).
  final VoidCallback? onLoginSucesso;
  final bool iniciarNoCadastro;

  const AuthScreen({super.key, this.onLoginSucesso, this.iniciarNoCadastro = false});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  final _chaveLogin = GlobalKey<FormState>();
  final _chaveCadastro = GlobalKey<FormState>();

  final _nome = TextEditingController();
  final _pousada = TextEditingController();
  final _telefone = TextEditingController();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  final _codigo = TextEditingController();
  final _novaSenha = TextEditingController();

  final _focoPousada = FocusNode();
  final _focoTel = FocusNode();
  final _focoEmailCad = FocusNode();
  final _focoSenhaCad = FocusNode();
  final _focoSenhaLogin = FocusNode();

  late bool _cadastro = widget.iniciarNoCadastro;
  bool _ocultar = true;
  bool _aceitou = false;
  bool _carregando = false;
  bool _confirmarEmail = false;
  bool _recuperar = false;
  bool _codigoVerificado = false;
  bool _trocando = false;
  String? _erro;
  String? _erroTermos;

  late final AnimationController _tremor =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  @override
  void dispose() {
    for (final c in [_nome, _pousada, _telefone, _email, _senha, _codigo, _novaSenha]) {
      c.dispose();
    }
    for (final f in [_focoPousada, _focoTel, _focoEmailCad, _focoSenhaCad, _focoSenhaLogin]) {
      f.dispose();
    }
    _tremor.dispose();
    super.dispose();
  }

  // ───────────────────── REGRAS ─────────────────────
  bool _emailValido(String t) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t.trim());

  int _forca(String s) {
    var p = 0;
    if (s.length >= 8) p++;
    if (RegExp(r'[a-z]').hasMatch(s) && RegExp(r'[A-Z]').hasMatch(s)) p++;
    if (RegExp(r'\d').hasMatch(s)) p++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(s) || s.length >= 12) p++;
    return p;
  }

  void _trocar(bool cadastro) {
    if (_carregando || _trocando || _cadastro == cadastro) return;
    _trocando = true;
    Future.delayed(const Duration(milliseconds: 460), () => _trocando = false);
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() {
      _cadastro = cadastro;
      _erro = null;
      _erroTermos = null;
    });
  }

  void _tremer() {
    HapticFeedback.mediumImpact();
    _tremor.forward(from: 0);
  }

  String _traduzir(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login credentials')) return 'E-mail ou senha incorretos.';
    if (m.contains('email not confirmed')) return 'Confirme seu e-mail antes de entrar. Veja sua caixa de entrada.';
    if (m.contains('token has expired') || m.contains('otp_expired') || (m.contains('invalid') && (m.contains('token') || m.contains('otp')))) {
      return 'Código inválido ou expirado. Confira os números ou peça um novo código.';
    }
    if (m.contains('different from the old password') || m.contains('same_password')) {
      return 'A nova senha precisa ser diferente da senha atual.';
    }
    if (m.contains('already registered') || m.contains('already been registered') || m.contains('user_already_exists')) {
      return 'Este e-mail já tem cadastro. Toque em "Entrar" para acessar.';
    }
    if (m.contains('database error saving new user')) {
      return 'O banco recusou criar a pousada. Rode o arquivo supabase_agenda_assinatura.sql de novo no SQL Editor do Supabase (ele corrige o cadastro). Se continuar, veja o erro em Logs > Postgres.';
    }
    if (m.contains('signups not allowed') || m.contains('signup is disabled') || m.contains('signup_disabled')) {
      return 'O cadastro está desligado no Supabase. Em Authentication > Sign In / Providers, ative "Allow new users to sign up".';
    }
    if (m.contains('email rate limit') || m.contains('over_email_send_rate_limit')) {
      return 'O Supabase atingiu o limite de e-mails por hora. Aguarde um pouco ou desligue "Confirm email" em Authentication > Sign In / Providers > Email.';
    }
    if (m.contains('password') && (m.contains('weak') || m.contains('least'))) {
      return 'Senha muito fraca. Use pelo menos 8 caracteres com letras e números.';
    }
    if (m.contains('too many') || m.contains('rate limit') || e.statusCode == '429') {
      return 'Muitas tentativas. Aguarde um pouco e tente de novo.';
    }
    final detalhe = e.message.trim().isEmpty ? '' : ' (${e.message})';
    return '${_cadastro ? 'Não foi possível criar a conta' : 'Não foi possível entrar'}$detalhe.';
  }

  static const _msgRede = 'Não foi possível conectar. Verifique sua internet e tente de novo.';

  Future<void> _enviar() async {
    if (_carregando) return;
    FocusScope.of(context).unfocus();
    setState(() => _erro = null);

    final camposOk = (_cadastro ? _chaveCadastro : _chaveLogin).currentState?.validate() ?? false;
    if (_cadastro && !_aceitou) {
      setState(() => _erroTermos = 'Para continuar, leia e aceite os Termos de Uso.');
      _tremer();
    }
    if (!camposOk || (_cadastro && !_aceitou)) return;

    setState(() => _carregando = true);
    try {
      final auth = Supabase.instance.client.auth;
      if (_cadastro) {
        final res = await auth.signUp(
          email: _email.text.trim(),
          password: _senha.text,
          data: {
            'nome_responsavel': _nome.text.trim(),
            'nome_pousada': _pousada.text.trim(),
            'telefone': _telefone.text.trim(),
            'aceitou_termos_em': DateTime.now().toUtc().toIso8601String(),
            'versao_termos': kVersaoTermos,
          },
        );
        if (!mounted) return;
        // Com "confirmar e-mail" ligado, um e-mail repetido volta sem identidades.
        if (res.user != null && (res.user!.identities?.isEmpty ?? false)) {
          setState(() => _erro = 'Este e-mail já tem cadastro. Toque em "Entrar" para acessar.');
          return;
        }
        if (res.session != null) {
          widget.onLoginSucesso?.call();
        } else {
          setState(() => _confirmarEmail = true);
        }
      } else {
        await auth.signInWithPassword(email: _email.text.trim(), password: _senha.text);
        if (!mounted) return;
        widget.onLoginSucesso?.call();
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _erro = _traduzir(e));
    } catch (_) {
      if (mounted) setState(() => _erro = _msgRede);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _esqueciSenha() async {
    if (_carregando) return;
    final email = _email.text.trim();
    if (!_emailValido(email)) {
      setState(() => _erro = 'Digite seu e-mail acima para receber o link de redefinição.');
      return;
    }
    setState(() {
      _erro = null;
      _carregando = true;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
    } on AuthException catch (e) {
      // Limite de e-mails: avisa. Qualquer outro erro: resposta neutra
      // (não revela se o e-mail existe).
      final m = e.message.toLowerCase();
      if (m.contains('rate limit') || e.statusCode == '429') {
        if (!mounted) return;
        setState(() {
          _carregando = false;
          _erro = _traduzir(e);
        });
        return;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = _msgRede;
      });
      return;
    }
    if (!mounted) return;
    _codigo.clear();
    _novaSenha.clear();
    _codigoVerificado = false;
    setState(() {
      _carregando = false;
      _recuperar = true;
    });
  }

  // ───────────────────── CÓDIGO DO E-MAIL ─────────────────────
  void _aviso(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: AuthPaleta.texto)),
        backgroundColor: AuthPaleta.destaqueProfundo,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  bool _codigoOk() => _codigo.text.trim().length >= 6;

  /// Confirma o e-mail do cadastro com o código recebido.
  Future<void> _confirmarCodigoCadastro() async {
    if (_carregando) return;
    if (!_codigoOk()) {
      setState(() => _erro = 'Digite o código de 6 números que enviamos por e-mail.');
      return;
    }
    setState(() {
      _erro = null;
      _carregando = true;
    });
    try {
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.signup,
        email: _email.text.trim(),
        token: _codigo.text.trim(),
      );
      if (!mounted) return;
      widget.onLoginSucesso?.call();
    } on AuthException catch (e) {
      if (mounted) setState(() => _erro = _traduzir(e));
    } catch (_) {
      if (mounted) setState(() => _erro = _msgRede);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _reenviarCodigoCadastro() async {
    if (_carregando) return;
    setState(() {
      _erro = null;
      _carregando = true;
    });
    try {
      await Supabase.instance.client.auth.resend(type: OtpType.signup, email: _email.text.trim());
      if (mounted) _aviso('Enviamos um novo código. Olhe também o spam.');
    } on AuthException catch (e) {
      if (mounted) setState(() => _erro = _traduzir(e));
    } catch (_) {
      if (mounted) setState(() => _erro = _msgRede);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _reenviarCodigoSenha() async {
    if (_carregando) return;
    setState(() {
      _erro = null;
      _carregando = true;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(_email.text.trim());
      if (mounted) _aviso('Se esse e-mail estiver cadastrado, enviamos um novo código.');
    } on AuthException catch (e) {
      if (mounted) setState(() => _erro = _traduzir(e));
    } catch (_) {
      if (mounted) setState(() => _erro = _msgRede);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  /// Valida o código e define a nova senha.
  Future<void> _redefinirSenha() async {
    if (_carregando) return;
    if (!_codigoVerificado && !_codigoOk()) {
      setState(() => _erro = 'Digite o código de 6 números que enviamos por e-mail.');
      return;
    }
    if (_novaSenha.text.length < 8) {
      setState(() => _erro = 'A nova senha precisa ter pelo menos 8 caracteres.');
      return;
    }
    setState(() {
      _erro = null;
      _carregando = true;
    });
    final auth = Supabase.instance.client.auth;
    try {
      if (!_codigoVerificado) {
        // Liga antes: o main.dart não pode mandar o usuário para dentro do app agora.
        kRecuperandoSenha.value = true;
        await auth.verifyOTP(type: OtpType.recovery, email: _email.text.trim(), token: _codigo.text.trim());
        _codigoVerificado = true;
      }
      await auth.updateUser(UserAttributes(password: _novaSenha.text));
      kRecuperandoSenha.value = false;
      if (!mounted) return;
      _aviso('Senha alterada com sucesso!');
      widget.onLoginSucesso?.call();
    } on AuthException catch (e) {
      if (mounted) setState(() => _erro = _traduzir(e));
    } catch (_) {
      if (mounted) setState(() => _erro = _msgRede);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _sairRecuperacao() async {
    kRecuperandoSenha.value = false;
    if (Supabase.instance.client.auth.currentSession != null) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
    }
    if (!mounted) return;
    _codigo.clear();
    _novaSenha.clear();
    _codigoVerificado = false;
    setState(() {
      _recuperar = false;
      _erro = null;
      _ocultar = true;
    });
  }

  // ───────────────────── BUILD ─────────────────────
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: (!_cadastro || _confirmarEmail) && !_recuperar,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_recuperar) {
          _sairRecuperacao();
        } else {
          _trocar(false);
        }
      },
      child: AuthFundo(
        child: _recuperar
            ? _painelRecuperar()
            : (_confirmarEmail ? _painelConfirmarEmail() : _principal()),
      ),
    );
  }

  Widget _principal() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const MarcaHotelPro(),
              const SizedBox(height: 30),
              AnimatedSize(
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                clipBehavior: Clip.none,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 420),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  // Vai para "Criar conta": a tela atual sai para a esquerda e a nova entra pela direita.
                  // Voltando: o contrário.
                  transitionBuilder: (child, anim) {
                    final entrando = child.key == ValueKey<bool>(_cadastro);
                    final lado = entrando ? (_cadastro ? 1.0 : -1.0) : (_cadastro ? -1.0 : 1.0);
                    return SlideTransition(
                      position: Tween<Offset>(begin: Offset(lado, 0), end: Offset.zero).animate(anim),
                      child: FadeTransition(opacity: anim, child: child),
                    );
                  },
                  layoutBuilder: (atual, anteriores) => Stack(
                    alignment: Alignment.topCenter,
                    clipBehavior: Clip.none,
                    children: [...anteriores, ?atual],
                  ),
                  child: _cadastro ? _telaCadastro() : _telaLogin(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────────────── TELA: ENTRAR ─────────────────────
  Widget _telaLogin() {
    return SizedBox(
      key: const ValueKey<bool>(false),
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cabecalho(false),
          const SizedBox(height: 26),
          _formLogin(),
          _caixaErro(),
          const SizedBox(height: 22),
          AuthBotao(texto: 'Entrar', icone: Icons.arrow_forward_rounded, carregando: _carregando, onTap: _enviar),
          const SizedBox(height: 22),
          Center(
            child: _pilula(
              pergunta: 'Ainda não tem conta?',
              acao: 'Criar conta',
              icone: Icons.arrow_forward_rounded,
              onTap: () => _trocar(true),
            ),
          ),
          const SizedBox(height: 20),
          _notaRodape(Icons.verified_user_outlined, AuthPaleta.textoSuave, 'Acesso exclusivo do responsável pela pousada.'),
        ],
      ),
    );
  }

  // ───────────────────── TELA: CRIAR CONTA ─────────────────────
  Widget _telaCadastro() {
    return SizedBox(
      key: const ValueKey<bool>(true),
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _pilula(pergunta: 'Já tem conta?', acao: 'Entrar', icone: Icons.arrow_back_rounded, voltar: true, onTap: () => _trocar(false)),
          const SizedBox(height: 22),
          _cabecalho(true),
          const SizedBox(height: 26),
          _formCadastro(),
          _caixaErro(),
          const SizedBox(height: 24),
          AuthBotao(texto: 'Criar minha conta grátis', icone: Icons.rocket_launch_rounded, carregando: _carregando, onTap: _enviar),
          const SizedBox(height: 20),
          _notaRodape(Icons.card_giftcard_rounded, AuthPaleta.sucesso, 'Cadastro grátis, sem cartão. Depois de entrar você escolhe começar 30 dias grátis.'),
        ],
      ),
    );
  }

  Widget _cabecalho(bool cadastro) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            cadastro ? 'Crie sua conta grátis' : 'Bem-vindo de volta',
            style: const TextStyle(color: AuthPaleta.texto, fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1.15),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          cadastro ? 'Leva menos de 1 minuto. Você usa o mesmo e-mail para entrar depois.' : 'Use o e-mail do responsável para acessar.',
          style: const TextStyle(color: AuthPaleta.textoSuave, fontSize: 15, height: 1.4),
        ),
      ],
    );
  }

  Widget _caixaErro() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      alignment: Alignment.topCenter,
      child: _erro == null
          ? const SizedBox(width: double.infinity)
          : Padding(padding: const EdgeInsets.only(top: 16), child: AuthCaixaErro(_erro!)),
    );
  }

  Widget _notaRodape(IconData icone, Color cor, String texto) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icone, size: 16, color: cor)),
        const SizedBox(width: 8),
        Expanded(child: Text(texto, style: const TextStyle(color: AuthPaleta.textoSuave, fontSize: 13, height: 1.4))),
      ],
    );
  }

  /// Botão pequeno em forma de pílula (ir para "Criar conta" ou voltar para "Entrar").
  Widget _pilula({
    required String pergunta,
    required String acao,
    required IconData icone,
    required VoidCallback onTap,
    bool voltar = false,
  }) {
    final seta = Icon(icone, size: 15, color: AuthPaleta.destaqueClaro);
    return Semantics(
      button: true,
      label: '$pergunta $acao',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: _carregando ? null : onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: AuthPaleta.borda.withAlpha(130)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (voltar) ...[seta, const SizedBox(width: 6)],
                Text(pergunta, style: const TextStyle(color: AuthPaleta.textoSuave, fontSize: 13)),
                const SizedBox(width: 6),
                Text(acao, style: const TextStyle(color: AuthPaleta.destaqueClaro, fontSize: 13, fontWeight: FontWeight.w800)),
                if (!voltar) ...[const SizedBox(width: 4), seta],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ───────────────────── FORMULÁRIOS ─────────────────────
  Widget _formLogin() {
    return Form(
      key: _chaveLogin,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Aparece(
              i: 0,
              child: AuthCampo(
                rotulo: 'E-mail',
                dica: 'voce@pousada.com',
                icone: Icons.mail_outline_rounded,
                controller: _email,
                teclado: TextInputType.emailAddress,
                autofill: const [AutofillHints.email],
                habilitado: !_carregando,
                validar: _validarEmail,
                aoEnviar: (_) => _focoSenhaLogin.requestFocus(),
              ),
            ),
            const SizedBox(height: 20),
            _Aparece(
              i: 1,
              child: AuthCampo(
                rotulo: 'Senha',
                dica: 'Digite sua senha',
                icone: Icons.lock_outline_rounded,
                controller: _senha,
                foco: _focoSenhaLogin,
                senha: true,
                ocultar: _ocultar,
                aoAlternar: () => setState(() => _ocultar = !_ocultar),
                autofill: const [AutofillHints.password],
                acao: TextInputAction.done,
                habilitado: !_carregando,
                validar: (v) => (v == null || v.isEmpty) ? 'Digite sua senha.' : null,
                aoEnviar: (_) => _enviar(),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _carregando ? null : _esqueciSenha,
                style: TextButton.styleFrom(foregroundColor: AuthPaleta.destaqueClaro, minimumSize: const Size(48, 40)),
                child: const Text('Esqueci a senha', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _validarEmail(String? v) {
    final t = v ?? '';
    if (t.trim().isEmpty) return 'Digite seu e-mail.';
    if (!_emailValido(t)) return 'E-mail inválido. Confira o que digitou.';
    return null;
  }

  Widget _formCadastro() {
    return Form(
      key: _chaveCadastro,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Aparece(
              i: 0,
              child: AuthCampo(
                rotulo: 'Seu nome',
                dica: 'Nome e sobrenome',
                icone: Icons.person_outline_rounded,
                controller: _nome,
                capitalizacao: TextCapitalization.words,
                autofill: const [AutofillHints.name],
                habilitado: !_carregando,
                validar: (v) => (v ?? '').trim().split(' ').where((p) => p.isNotEmpty).length < 2 ? 'Digite nome e sobrenome.' : null,
                aoEnviar: (_) => _focoPousada.requestFocus(),
              ),
            ),
            const SizedBox(height: 18),
            _Aparece(
              i: 1,
              child: AuthCampo(
                rotulo: 'Nome da pousada',
                dica: 'Ex.: Pousada Recanto do Sol',
                icone: Icons.hotel_outlined,
                controller: _pousada,
                foco: _focoPousada,
                capitalizacao: TextCapitalization.words,
                habilitado: !_carregando,
                validar: (v) => (v ?? '').trim().length < 2 ? 'Digite o nome da pousada.' : null,
                aoEnviar: (_) => _focoTel.requestFocus(),
              ),
            ),
            const SizedBox(height: 18),
            _Aparece(
              i: 2,
              child: AuthCampo(
                rotulo: 'WhatsApp / telefone',
                dica: '(83) 99999-9999',
                icone: Icons.phone_outlined,
                controller: _telefone,
                foco: _focoTel,
                teclado: TextInputType.phone,
                formatadores: [TelefoneInputFormatter()],
                autofill: const [AutofillHints.telephoneNumber],
                habilitado: !_carregando,
                validar: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 10 ? 'Digite o telefone com DDD.' : null,
                aoEnviar: (_) => _focoEmailCad.requestFocus(),
              ),
            ),
            const SizedBox(height: 18),
            _Aparece(
              i: 3,
              child: AuthCampo(
                rotulo: 'E-mail',
                dica: 'voce@pousada.com',
                icone: Icons.mail_outline_rounded,
                controller: _email,
                foco: _focoEmailCad,
                teclado: TextInputType.emailAddress,
                autofill: const [AutofillHints.email],
                habilitado: !_carregando,
                validar: _validarEmail,
                aoEnviar: (_) => _focoSenhaCad.requestFocus(),
              ),
            ),
            const SizedBox(height: 18),
            _Aparece(
              i: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AuthCampo(
                    rotulo: 'Crie uma senha',
                    dica: 'Mínimo 8 caracteres',
                    icone: Icons.lock_outline_rounded,
                    controller: _senha,
                    foco: _focoSenhaCad,
                    senha: true,
                    ocultar: _ocultar,
                    aoAlternar: () => setState(() => _ocultar = !_ocultar),
                    autofill: const [AutofillHints.newPassword],
                    acao: TextInputAction.done,
                    habilitado: !_carregando,
                    aoMudar: (_) => setState(() {}),
                    validar: (v) {
                      final s = v ?? '';
                      if (s.length < 8) return 'Use pelo menos 8 caracteres.';
                      if (!RegExp(r'[A-Za-z]').hasMatch(s) || !RegExp(r'\d').hasMatch(s)) return 'Misture letras e números.';
                      return null;
                    },
                    aoEnviar: (_) => _enviar(),
                  ),
                  const SizedBox(height: 10),
                  _medidorSenha(),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _Aparece(i: 5, child: _caixaTermos()),
          ],
        ),
      ),
    );
  }

  Widget _medidorSenha() {
    final f = _forca(_senha.text);
    const rotulos = ['Muito fraca', 'Fraca', 'Média', 'Boa', 'Forte'];
    final cor = [AuthPaleta.erro, AuthPaleta.erro, const Color(0xFFF59E0B), AuthPaleta.sucesso, AuthPaleta.sucesso][f];
    return Row(
      children: [
        for (var i = 0; i < 4; i++)
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              height: 5,
              margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
              decoration: BoxDecoration(color: i < f ? cor : AuthPaleta.campo, borderRadius: BorderRadius.circular(9)),
            ),
          ),
        const SizedBox(width: 12),
        SizedBox(
          width: 82,
          child: Text(_senha.text.isEmpty ? '' : rotulos[f], textAlign: TextAlign.right, style: TextStyle(color: cor, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  // ───────────────────── CAIXINHA DE TERMOS ─────────────────────
  Widget _caixaTermos() {
    return AnimatedBuilder(
      animation: _tremor,
      builder: (_, child) {
        final t = _tremor.value;
        final dx = math.sin(t * math.pi * 6) * 9 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _carregando
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _aceitou = !_aceitou;
                        _erroTermos = null;
                      });
                    },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _aceitou ? AuthPaleta.destaque.withAlpha(24) : AuthPaleta.campo,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _erroTermos != null ? AuthPaleta.erro : (_aceitou ? AuthPaleta.destaqueClaro : AuthPaleta.borda),
                    width: _aceitou || _erroTermos != null ? 1.8 : 1,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      checked: _aceitou,
                      label: 'Li e aceito os Termos de Uso e a Política de Privacidade',
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutBack,
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: _aceitou ? AuthPaleta.destaque : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _aceitou ? AuthPaleta.destaque : AuthPaleta.borda, width: 1.8),
                        ),
                        child: AnimatedScale(
                          scale: _aceitou ? 1 : 0,
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutBack,
                          child: const Icon(Icons.check_rounded, size: 19, color: AuthPaleta.fundo),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: const TextStyle(color: AuthPaleta.textoSuave, fontSize: 13.5, height: 1.5),
                          children: [
                            const TextSpan(text: 'Li e aceito os '),
                            _link('Termos de Uso', () => abrirTermos(context)),
                            const TextSpan(text: ' e a '),
                            _link('Política de Privacidade', () => abrirTermos(context, privacidade: true)),
                            const TextSpan(text: '.'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_erroTermos != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Text(_erroTermos!, style: const TextStyle(color: AuthPaleta.erro, fontSize: 13, fontWeight: FontWeight.w500)),
            ),
        ],
      ),
    );
  }

  InlineSpan _link(String texto, VoidCallback onTap) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        onTap: onTap,
        child: Text(
          texto,
          style: const TextStyle(
            color: AuthPaleta.destaqueClaro,
            fontSize: 13.5,
            height: 1.5,
            fontWeight: FontWeight.w800,
            decoration: TextDecoration.underline,
            decorationColor: AuthPaleta.destaqueClaro,
          ),
        ),
      ),
    );
  }

  // ───────────────────── CONFIRMAR E-MAIL ─────────────────────
  Widget _painelConfirmarEmail() {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _iconeEmail(),
                const SizedBox(height: 28),
                const Text(
                  'Digite o código',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AuthPaleta.texto, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.6),
                ),
                const SizedBox(height: 12),
                Text(
                  'Enviamos um código de 6 números para\n${_email.text.trim()}\n\nOlhe também o spam.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AuthPaleta.textoSuave, fontSize: 15, height: 1.5),
                ),
                const SizedBox(height: 24),
                AuthCampo(
                  rotulo: 'Código',
                  dica: '000000',
                  icone: Icons.pin_outlined,
                  controller: _codigo,
                  teclado: TextInputType.number,
                  formatadores: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                  acao: TextInputAction.done,
                  habilitado: !_carregando,
                  aoEnviar: (_) => _confirmarCodigoCadastro(),
                ),
                _caixaErro(),
                const SizedBox(height: 24),
                AuthBotao(
                  texto: 'Confirmar e entrar',
                  icone: Icons.check_rounded,
                  carregando: _carregando,
                  onTap: _confirmarCodigoCadastro,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _carregando ? null : _reenviarCodigoCadastro,
                  style: TextButton.styleFrom(foregroundColor: AuthPaleta.destaqueClaro, minimumSize: const Size(48, 44)),
                  child: const Text('Reenviar código', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                TextButton(
                  onPressed: _carregando
                      ? null
                      : () => setState(() {
                            _confirmarEmail = false;
                            _cadastro = false;
                            _erro = null;
                            _codigo.clear();
                            _senha.clear();
                          }),
                  style: TextButton.styleFrom(foregroundColor: AuthPaleta.textoSuave, minimumSize: const Size(48, 44)),
                  child: const Text('Voltar para entrar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _painelRecuperar() {
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _iconeEmail(),
                const SizedBox(height: 28),
                const Text(
                  'Redefinir senha',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AuthPaleta.texto, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.6),
                ),
                const SizedBox(height: 12),
                Text(
                  'Se ${_email.text.trim()} estiver cadastrado, enviamos um código de 6 números.\n\nDigite o código e escolha a nova senha. Olhe também o spam.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AuthPaleta.textoSuave, fontSize: 15, height: 1.5),
                ),
                const SizedBox(height: 24),
                if (!_codigoVerificado) ...[
                  AuthCampo(
                    rotulo: 'Código',
                    dica: '000000',
                    icone: Icons.pin_outlined,
                    controller: _codigo,
                    teclado: TextInputType.number,
                    formatadores: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                    habilitado: !_carregando,
                  ),
                  const SizedBox(height: 20),
                ],
                AuthCampo(
                  rotulo: 'Nova senha',
                  dica: 'Mínimo de 8 caracteres',
                  icone: Icons.lock_outline_rounded,
                  controller: _novaSenha,
                  senha: true,
                  ocultar: _ocultar,
                  aoAlternar: () => setState(() => _ocultar = !_ocultar),
                  acao: TextInputAction.done,
                  habilitado: !_carregando,
                  aoEnviar: (_) => _redefinirSenha(),
                ),
                _caixaErro(),
                const SizedBox(height: 24),
                AuthBotao(
                  texto: 'Salvar nova senha',
                  icone: Icons.check_rounded,
                  carregando: _carregando,
                  onTap: _redefinirSenha,
                ),
                const SizedBox(height: 8),
                if (!_codigoVerificado)
                  TextButton(
                    onPressed: _carregando ? null : _reenviarCodigoSenha,
                    style: TextButton.styleFrom(foregroundColor: AuthPaleta.destaqueClaro, minimumSize: const Size(48, 44)),
                    child: const Text('Reenviar código', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                TextButton(
                  onPressed: _carregando ? null : _sairRecuperacao,
                  style: TextButton.styleFrom(foregroundColor: AuthPaleta.textoSuave, minimumSize: const Size(48, 44)),
                  child: const Text('Voltar para entrar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconeEmail() {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: Curves.elasticOut,
      builder: (_, v, child) => Transform.scale(scale: v, child: child),
      child: Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AuthPaleta.sucesso.withAlpha(30),
          border: Border.all(color: AuthPaleta.sucesso.withAlpha(120), width: 1.5),
        ),
        child: const Icon(Icons.mark_email_read_rounded, size: 46, color: AuthPaleta.sucesso),
      ),
    );
  }
}

/// Faz o campo "subir" suavemente; [i] maior = aparece um pouco depois.
class _Aparece extends StatelessWidget {
  final int i;
  final Widget child;
  const _Aparece({required this.i, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + i * 90),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: c),
      ),
      child: child,
    );
  }
}