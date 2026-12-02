import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Mesma paleta da tela de login, para as telas de entrada ficarem iguais.
class AuthPaleta {
  static const fundo = Color(0xFF0C141D);
  static const campo = Color(0xFF131E2A);
  static const borda = Color(0xFF6B7F96);
  static const texto = Color(0xFFEAF0F7);
  static const textoSuave = Color(0xFFA6B4C6);
  static const dica = Color(0xFF8393A8);
  static const destaque = Color(0xFF6EA8F0);
  static const destaqueClaro = Color(0xFFA8CBF8);
  static const destaqueProfundo = Color(0xFF15263B);
  static const erro = Color(0xFFFF6B6B);
  static const sucesso = Color(0xFF3DBE8B);
}

/// Fundo com brilho no canto. Coloque o conteúdo em [child].
class AuthFundo extends StatelessWidget {
  final Widget child;
  const AuthFundo({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthPaleta.fundo,
      body: Stack(
        children: [
          Positioned(
            top: -140,
            right: -140,
            width: 380,
            height: 380,
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [AuthPaleta.destaque.withAlpha(70), AuthPaleta.destaque.withAlpha(0)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -160,
            left: -160,
            width: 380,
            height: 380,
            child: ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [const Color(0xFF3DBE8B).withAlpha(34), const Color(0xFF3DBE8B).withAlpha(0)],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(child: child),
        ],
      ),
    );
  }
}

class MarcaHotelPro extends StatelessWidget {
  final double tamanho;
  const MarcaHotelPro({super.key, this.tamanho = 52});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'HotelPro, gestão de pousadas',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: tamanho,
            height: tamanho,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tamanho * 0.31),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AuthPaleta.destaqueClaro, AuthPaleta.destaque],
              ),
              boxShadow: [BoxShadow(color: AuthPaleta.destaque.withAlpha(90), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: Icon(Icons.hotel_rounded, color: AuthPaleta.fundo, size: tamanho * 0.54),
          ),
          const SizedBox(width: 14),
          Text.rich(
            const TextSpan(
              children: [
                TextSpan(text: 'Hotel', style: TextStyle(color: AuthPaleta.texto, fontWeight: FontWeight.w800)),
                TextSpan(text: 'Pro', style: TextStyle(color: AuthPaleta.destaqueClaro, fontWeight: FontWeight.w400)),
              ],
            ),
            style: TextStyle(fontSize: tamanho * 0.46, letterSpacing: -0.6, height: 1.1),
          ),
        ],
      ),
    );
  }
}

/// Campo estilo "cartão": selo com ícone à esquerda, rótulo que flutua,
/// brilho suave ao focar e mensagem de erro animada embaixo.
class AuthCampo extends StatefulWidget {
  final String rotulo;
  final String dica;
  final IconData icone;
  final TextEditingController controller;
  final TextInputType? teclado;
  final bool senha;
  final bool ocultar;
  final VoidCallback? aoAlternar;
  final String? Function(String?)? validar;
  final List<TextInputFormatter>? formatadores;
  final TextInputAction acao;
  final FocusNode? foco;
  final ValueChanged<String>? aoEnviar;
  final ValueChanged<String>? aoMudar;
  final Iterable<String>? autofill;
  final TextCapitalization capitalizacao;
  final bool habilitado;

  const AuthCampo({
    super.key,
    required this.rotulo,
    required this.dica,
    required this.icone,
    required this.controller,
    this.teclado,
    this.senha = false,
    this.ocultar = false,
    this.aoAlternar,
    this.validar,
    this.formatadores,
    this.acao = TextInputAction.next,
    this.foco,
    this.aoEnviar,
    this.aoMudar,
    this.autofill,
    this.capitalizacao = TextCapitalization.none,
    this.habilitado = true,
  });

  @override
  State<AuthCampo> createState() => _AuthCampoState();
}

class _AuthCampoState extends State<AuthCampo> {
  FocusNode? _proprio;
  FocusNode get _foco => widget.foco ?? (_proprio ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _foco.addListener(_mudouFoco);
  }

  void _mudouFoco() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _foco.removeListener(_mudouFoco);
    _proprio?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final focado = _foco.hasFocus;

    return FormField<String>(
      validator: (_) => w.validar?.call(w.controller.text),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      builder: (state) {
        final erro = state.errorText;
        final temErro = erro != null;
        final corBorda = temErro ? AuthPaleta.erro : (focado ? AuthPaleta.destaque : Colors.white.withAlpha(22));
        final corBrilho = temErro ? AuthPaleta.erro : AuthPaleta.destaque;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: focado
                      ? const [Color(0xFF1B3049), Color(0xFF132235)]
                      : const [Color(0xFF142030), Color(0xFF101A27)],
                ),
                border: Border.all(color: corBorda, width: focado || temErro ? 1.6 : 1),
                boxShadow: [
                  BoxShadow(
                    color: corBrilho.withAlpha(focado || temErro ? 64 : 0),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.all(8),
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: temErro
                            ? [AuthPaleta.erro.withAlpha(60), AuthPaleta.erro.withAlpha(30)]
                            : (focado
                                ? const [AuthPaleta.destaqueClaro, AuthPaleta.destaque]
                                : const [Color(0x1AFFFFFF), Color(0x0AFFFFFF)]),
                      ),
                    ),
                    child: Icon(
                      w.icone,
                      size: 21,
                      color: temErro ? AuthPaleta.erro : (focado ? AuthPaleta.fundo : AuthPaleta.destaqueClaro),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: w.controller,
                      focusNode: _foco,
                      enabled: w.habilitado,
                      keyboardType: w.teclado,
                      keyboardAppearance: Brightness.dark,
                      textInputAction: w.acao,
                      textCapitalization: w.capitalizacao,
                      inputFormatters: w.formatadores,
                      obscureText: w.senha && w.ocultar,
                      autocorrect: !w.senha && w.teclado != TextInputType.emailAddress,
                      enableSuggestions: !w.senha && w.teclado != TextInputType.emailAddress,
                      autofillHints: w.autofill,
                      cursorColor: AuthPaleta.destaqueClaro,
                      style: const TextStyle(color: AuthPaleta.texto, fontSize: 16, fontWeight: FontWeight.w600),
                      onChanged: (v) {
                        state.didChange(v);
                        w.aoMudar?.call(v);
                      },
                      onSubmitted: w.aoEnviar,
                      decoration: InputDecoration(
                        labelText: w.rotulo,
                        hintText: w.dica,
                        labelStyle: TextStyle(color: focado ? AuthPaleta.destaqueClaro : AuthPaleta.dica, fontSize: 15, fontWeight: FontWeight.w600),
                        floatingLabelStyle: TextStyle(color: temErro ? AuthPaleta.erro : AuthPaleta.destaqueClaro, fontSize: 15, fontWeight: FontWeight.w700),
                        hintStyle: TextStyle(color: AuthPaleta.dica.withAlpha(150), fontWeight: FontWeight.w400),
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 19, horizontal: 4),
                      ),
                    ),
                  ),
                  if (w.senha)
                    IconButton(
                      tooltip: w.ocultar ? 'Mostrar senha' : 'Ocultar senha',
                      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                      icon: Icon(
                        w.ocultar ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: AuthPaleta.textoSuave,
                        size: 21,
                      ),
                      onPressed: w.aoAlternar,
                    )
                  else
                    const SizedBox(width: 14),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topLeft,
              child: erro == null
                  ? const SizedBox(width: double.infinity)
                  : Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8, left: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icon(Icons.error_outline_rounded, size: 15, color: AuthPaleta.erro),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(erro, style: const TextStyle(color: AuthPaleta.erro, fontSize: 13, fontWeight: FontWeight.w600, height: 1.3)),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Botão grande principal (ou secundário com [contorno]).
class AuthBotao extends StatelessWidget {
  final String texto;
  final VoidCallback? onTap;
  final bool carregando;
  final bool contorno;
  final IconData? icone;
  final Color? cor;

  const AuthBotao({
    super.key,
    required this.texto,
    required this.onTap,
    this.carregando = false,
    this.contorno = false,
    this.icone,
    this.cor,
  });

  @override
  Widget build(BuildContext context) {
    final fundo = cor ?? AuthPaleta.destaque;
    final conteudo = carregando
        ? SizedBox(
            height: 22,
            width: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: contorno ? AuthPaleta.destaqueClaro : AuthPaleta.fundo),
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
              if (icone != null) ...[const SizedBox(width: 10), Icon(icone, size: 20)],
            ],
          );

    return Semantics(
      button: true,
      enabled: onTap != null && !carregando,
      label: carregando ? 'Aguarde' : texto,
      excludeSemantics: true,
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: contorno
            ? OutlinedButton(
                onPressed: carregando ? null : onTap,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AuthPaleta.texto,
                  side: const BorderSide(color: AuthPaleta.borda, width: 1.4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: conteudo,
              )
            : ElevatedButton(
                onPressed: carregando ? null : onTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: fundo,
                  foregroundColor: AuthPaleta.fundo,
                  disabledBackgroundColor: fundo,
                  disabledForegroundColor: AuthPaleta.fundo,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: conteudo,
              ),
      ),
    );
  }
}

class AuthCaixaErro extends StatelessWidget {
  final String mensagem;
  const AuthCaixaErro(this.mensagem, {super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AuthPaleta.erro.withAlpha(26),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AuthPaleta.erro.withAlpha(120)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(Icons.error_outline_rounded, size: 18, color: AuthPaleta.erro),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(mensagem, style: const TextStyle(color: AuthPaleta.texto, fontSize: 13.5, height: 1.35))),
          ],
        ),
      ),
    );
  }
}