
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../root/sessao.dart';

const corHome = Color(0xFF902222);

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  bool get ehAdministrador {
    final funcao = (Sessao.usuario?['funcao'] ?? '')
        .toString()
        .trim()
        .toUpperCase();

    return funcao == 'ADM' ||
        funcao == 'ADMIN' ||
        funcao == 'ADMINISTRADOR';
  }

  Future<void> sair(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('usuario');

    await Sessao.limpar();

    if (!context.mounted) return;

    Navigator.pushNamedAndRemoveUntil(
      context,
      '/login',
      (route) => false,
    );
  }

  Future<void> abrirNoticia(
    BuildContext context,
    String endereco,
  ) async {
    final uri = Uri.parse(endereco);

    try {
      final abriu = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!abriu && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível abrir a notícia.'),
            backgroundColor: corHome,
          ),
        );
      }
    } catch (_) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erro ao abrir o link da notícia.'),
          backgroundColor: corHome,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final fundo = tema.scaffoldBackgroundColor;
    final cartao = tema.cardColor;
    final texto = cores.onSurface;
    final textoSecundario = cores.onSurfaceVariant;
    final borda = cores.outlineVariant;

    final administrador = ehAdministrador;

    return Scaffold(
      backgroundColor: fundo,

      appBar: AppBar(
        backgroundColor: fundo,
        foregroundColor: texto,
        elevation: 0,

        leading: Icon(
          Icons.menu_book_rounded,
          color: texto,
          size: 27,
        ),

        title: Text(
          'BiblioSesi',
          style: TextStyle(
            color: texto,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),

        centerTitle: true,

        actions: [
          Builder(
            builder: (context) {
              return IconButton(
                tooltip: 'Abrir menu',
                onPressed: () {
                  Scaffold.of(context).openEndDrawer();
                },
                icon: Icon(
                  Icons.menu,
                  color: texto,
                ),
              );
            },
          ),
        ],
      ),

      endDrawer: _menu(context, administrador),

      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 30),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),

              decoration: BoxDecoration(
                color: cartao,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borda),
              ),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  Container(
                    padding: const EdgeInsets.all(10),

                    decoration: BoxDecoration(
                      color: corHome,
                      borderRadius: BorderRadius.circular(12),
                    ),

                    child: Icon(
                      administrador
                          ? Icons.admin_panel_settings_rounded
                          : Icons.auto_stories_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),

                  const SizedBox(height: 18),

                  Text(
                    administrador
                        ? 'Bem-vindo à Administração'
                        : 'Bem-vindo à BiblioSesi',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.bold,
                      color: texto,
                    ),
                  ),

                  const SizedBox(height: 10),

                  Text(
                    administrador
                        ? 'Acesse o painel administrativo para gerenciar empréstimos e usuários da biblioteca. Você também pode consultar o catálogo e cadastrar livros.'
                        : 'Encontre sua próxima leitura, consulte seus empréstimos e acompanhe suas reservas.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.6,
                      color: textoSecundario,
                    ),
                  ),

                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    height: 47,

                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pushNamed(
                          context,
                          administrador
                              ? '/administracao'
                              : '/catalogo',
                        );
                      },

                      icon: Icon(
                        administrador
                            ? Icons.admin_panel_settings
                            : Icons.search,
                      ),

                      label: Text(
                        administrador
                            ? 'Acessar administração'
                            : 'Explorar catálogo',
                      ),

                      style: ElevatedButton.styleFrom(
                        backgroundColor: corHome,
                        foregroundColor: Colors.white,
                        elevation: 0,

                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),

                  if (administrador) ...[
                    const SizedBox(height: 10),

                    SizedBox(
                      width: double.infinity,
                      height: 47,

                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pushNamed(context, '/catalogo');
                        },

                        icon: const Icon(Icons.menu_book_outlined),

                        label: const Text('Acessar catálogo'),

                        style: OutlinedButton.styleFrom(
                          foregroundColor: texto,
                          side: const BorderSide(color: corHome),

                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 30),

            Row(
              children: [
                Icon(
                  Icons.newspaper_rounded,
                  color: texto,
                  size: 23,
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: Text(
                    'Notícias da semana',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                      color: texto,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 7),

            Text(
              'Novidades sobre livros, leitura e literatura.',
              style: TextStyle(
                fontSize: 13,
                color: textoSecundario,
              ),
            ),

            const SizedBox(height: 20),

            _noticia(
              context,
              'Mês do livro: veja 7 caminhos para formar leitores na era digital',
              'Educadores apontam estratégias práticas para estimular a leitura de crianças e adolescentes em meio à disputa com as telas.',
              'assets/img/leitura-era-digital.webp',
              'https://www.cnnbrasil.com.br/educacao/mes-do-livro-veja-7-caminhos-para-formar-leitores-na-era-digital/',
            ),

            _noticia(
              context,
              '15 escritoras brasileiras para conhecer e ler em 2026',
              'Conheça autoras brasileiras de diferentes gêneros e descubra novas possibilidades para sua próxima leitura.',
              'assets/img/escritoras.jpg',
              'https://www.metropoles.com/entretenimento/literatura/15-escritoras-brasileiras-para-conhecer-e-ler-em-2026',
            ),

            _noticia(
              context,
              'Prêmio contempla escritores regionais e jovens escritores',
              'Conheça o Prêmio Multiverso de Literatura, que valoriza a produção literária regional e incentiva novos talentos.',
              'assets/img/bibliosesi_mobile.jpeg',
              'https://premiomultiverso.com.br/',
            ),

            _noticia(
              context,
              'Livros gratuitos em aplicativo do MEC? Saiba como utilizar a plataforma',
              'Conheça a plataforma MEC Livros e saiba como acessar seu catálogo de obras literárias.',
              'assets/img/livros-mec-livros.jpg',
              'https://www.cnnbrasil.com.br/educacao/livros-gratuitos-em-aplicativo-do-mec-saiba-como-utilizar-a-plataforma/',
            ),
          ],
        ),
      ),
    );
  }

  Widget _noticia(
    BuildContext context,
    String titulo,
    String descricao,
    String imagem,
    String endereco,
  ) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final cartao = tema.cardColor;
    final texto = cores.onSurface;
    final textoSecundario = cores.onSurfaceVariant;
    final borda = cores.outlineVariant;

    return Container(
      margin: const EdgeInsets.only(bottom: 18),

      decoration: BoxDecoration(
        color: cartao,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: borda),
      ),

      clipBehavior: Clip.antiAlias,

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          SizedBox(
            width: double.infinity,
            height: 185,

            child: Image.asset(
              imagem,
              fit: BoxFit.cover,

              errorBuilder: (context, error, stackTrace) {
                return Container(
                  color: cores.surface,

                  child: Center(
                    child: Icon(
                      Icons.menu_book_rounded,
                      size: 55,
                      color: textoSecundario,
                    ),
                  ),
                );
              },
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),

                  decoration: BoxDecoration(
                    color: corHome,
                    borderRadius: BorderRadius.circular(6),
                  ),

                  child: const Text(
                    'LITERATURA',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 18,
                    height: 1.35,
                    fontWeight: FontWeight.bold,
                    color: texto,
                  ),
                ),

                const SizedBox(height: 9),

                Text(
                  descricao,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.6,
                    color: textoSecundario,
                  ),
                ),

                const SizedBox(height: 16),

                SizedBox(
                  width: double.infinity,

                  child: OutlinedButton.icon(
                    onPressed: () {
                      abrirNoticia(context, endereco);
                    },

                    icon: const Icon(
                      Icons.open_in_new,
                      size: 18,
                    ),

                    label: const Text('Veja a matéria completa'),

                    style: OutlinedButton.styleFrom(
                      foregroundColor: texto,

                      side: const BorderSide(
                        color: corHome,
                      ),

                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),

                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _menu(BuildContext context, bool administrador) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final cartao = tema.cardColor;
    final texto = cores.onSurface;
    final textoSecundario = cores.onSurfaceVariant;
    final borda = cores.outlineVariant;

    return Drawer(
      width: MediaQuery.of(context).size.width * 0.82,

      backgroundColor: cartao,

      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 28),

            Container(
              width: 76,
              height: 76,

              decoration: BoxDecoration(
                color: corHome,
                borderRadius: BorderRadius.circular(20),
              ),

              child: Icon(
                administrador
                    ? Icons.admin_panel_settings_rounded
                    : Icons.local_library_rounded,
                color: Colors.white,
                size: 44,
              ),
            ),

            const SizedBox(height: 13),

            Text(
              'BiblioSesi',
              style: TextStyle(
                color: texto,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              administrador
                  ? 'Painel do administrador'
                  : 'Sua biblioteca digital',
              style: TextStyle(
                color: textoSecundario,
                fontSize: 12,
              ),
            ),

            const SizedBox(height: 25),

            Divider(
              color: borda,
              indent: 20,
              endIndent: 20,
            ),

            const SizedBox(height: 10),

            _itemMenu(
              context,
              Icons.home_outlined,
              'Início',
              () => Navigator.pop(context),
            ),

            _itemMenu(
              context,
              Icons.person_outline,
              'Perfil do usuário',
              () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/perfil');
              },
            ),

            if (administrador)
              _itemMenu(
                context,
                Icons.admin_panel_settings_outlined,
                'Administração',
                () {
                  Navigator.pop(context);
                  Navigator.pushNamed(context, '/administracao');
                },
              ),

            if (!administrador)
              _itemMenu(
                context,
                Icons.bookmark_border,
                'Empréstimos',
                () {
                  Navigator.pop(context);
                  Navigator.pushNamed(context, '/emprestimos');
                },
              ),

            // O catálogo fica disponível para ALUNO e ADM.
            _itemMenu(
              context,
              Icons.menu_book_outlined,
              'Catálogo',
              () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/catalogo');
              },
            ),

            const Spacer(),

            Divider(
              color: borda,
              indent: 20,
              endIndent: 20,
            ),

            _itemMenu(
              context,
              Icons.logout,
              'Sair da conta',
              () => sair(context),
            ),

            const SizedBox(height: 15),
          ],
        ),
      ),
    );
  }

  Widget _itemMenu(
    BuildContext context,
    IconData icone,
    String texto,
    VoidCallback onTap,
  ) {
    final cores = Theme.of(context).colorScheme;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),

      onTap: onTap,

      leading: Icon(
        icone,
        color: cores.onSurfaceVariant,
        size: 23,
      ),

      title: Text(
        texto,
        style: TextStyle(
          color: cores.onSurface,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),

      trailing: Icon(
        Icons.chevron_right,
        color: cores.onSurfaceVariant,
        size: 20,
      ),
    );
  }
}
