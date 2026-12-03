import 'package:flutter/material.dart';

import 'auth_visual.dart';

/// Mude aqui quando atualizar os termos (fica gravado junto com o aceite).
const String kVersaoTermos = '1.0';

/// Abre os Termos de Uso (ou a Política de Privacidade) em uma folha deslizante.
void abrirTermos(BuildContext context, {bool privacidade = false}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => FolhaTermos(privacidade: privacidade),
  );
}

// =============================================================================
//  TEXTOS (MODELO — peça revisão de um advogado antes de publicar)
// =============================================================================
class FolhaTermos extends StatelessWidget {
  final bool privacidade;
  const FolhaTermos({super.key, required this.privacidade});

  static const _termos = [
    ('1. Sobre o HotelPro', 'O HotelPro é um aplicativo de gestão para pousadas e pequenas hospedagens: quartos, hóspedes, reservas e caixa. Ao criar a conta, você declara ser o responsável pela pousada cadastrada.'),
    ('2. Cadastro e conta', 'Você deve informar dados verdadeiros e manter sua senha em segredo. Tudo o que for feito com o seu login é de sua responsabilidade.'),
    ('3. Teste grátis e planos', 'O cadastro é gratuito. Ao iniciar o teste, você usa o app por 30 dias sem custo. Depois, para continuar, é preciso assinar o plano mensal (R\$ 20,00 por mês) ou anual. A cobrança é feita pela loja de aplicativos (Google Play) e pode ser cancelada a qualquer momento nas configurações da sua conta Google.'),
    ('4. Seus dados e dos seus hóspedes', 'Os dados que você registra (hóspedes, reservas, valores) pertencem a você. Você é o controlador desses dados e deve ter base legal para registrá-los, conforme a LGPD.'),
    ('5. Uso permitido', 'É proibido usar o app para fins ilegais, tentar acessar dados de outras pousadas ou interferir no funcionamento do serviço.'),
    ('6. Cancelamento', 'Você pode parar de usar o app quando quiser. Podemos suspender contas que violem estes termos.'),
    ('7. Alterações', 'Estes termos podem ser atualizados. Avisaremos no app quando houver mudanças importantes.'),
  ];

  static const _priv = [
    ('1. Quais dados coletamos', 'Seus dados de cadastro (nome, e-mail, telefone, cidade, nome da pousada) e os dados que você mesmo registra no app (quartos, hóspedes, reservas e financeiro).'),
    ('2. Para que usamos', 'Para criar sua conta, fazer o app funcionar, sincronizar seus aparelhos, cobrar a assinatura e dar suporte.'),
    ('3. Com quem compartilhamos', 'Não vendemos seus dados. Usamos provedores de infraestrutura (como banco de dados e login) e a Google Play para pagamentos, apenas para o app funcionar.'),
    ('4. Segurança', 'Cada pousada só enxerga os próprios dados. As comunicações são protegidas por criptografia.'),
    ('5. Seus direitos (LGPD)', 'Você pode pedir acesso, correção ou exclusão dos seus dados a qualquer momento pelo contato de suporte do app.'),
    ('6. Contato', 'Dúvidas sobre privacidade: use o e-mail de suporte informado na página do app na Play Store.'),
  ];

  @override
  Widget build(BuildContext context) {
    final itens = privacidade ? _priv : _termos;
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            decoration: const BoxDecoration(
              color: AuthPaleta.campo,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.fromBorderSide(BorderSide(color: AuthPaleta.borda, width: 1)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(width: 44, height: 5, decoration: BoxDecoration(color: AuthPaleta.borda, borderRadius: BorderRadius.circular(9))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 16, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          privacidade ? 'Política de Privacidade' : 'Termos de Uso',
                          style: const TextStyle(color: AuthPaleta.texto, fontSize: 20, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fechar',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded, color: AuthPaleta.textoSuave),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
                    children: [
                      Text('Versão $kVersaoTermos', style: const TextStyle(color: AuthPaleta.dica, fontSize: 12)),
                      const SizedBox(height: 14),
                      for (final (titulo, texto) in itens) ...[
                        Text(titulo, style: const TextStyle(color: AuthPaleta.texto, fontSize: 15, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(texto, style: const TextStyle(color: AuthPaleta.textoSuave, fontSize: 14, height: 1.5)),
                        const SizedBox(height: 18),
                      ],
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