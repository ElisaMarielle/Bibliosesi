
import 'package:flutter/material.dart';

import 'root/sessao.dart';
import 'root/theme.dart';
import 'root/theme_controller.dart';

import 'ui/splash.dart';
import 'ui/login.dart';
import 'ui/cadastro_usuario.dart';
import 'ui/home.dart';
import 'ui/catalogo.dart';
import 'ui/emprestimos.dart';
import 'ui/perfil.dart';
import 'ui/cadastro.dart';
import 'ui/administracao.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Sessao.carregar();
  await AppThemeController.carregar();

  runApp(const BiblioSesiApp());
}

class BiblioSesiApp extends StatelessWidget {
  const BiblioSesiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppThemeController.modo,

      builder: (context, modo, child) {
        return MaterialApp(
          title: 'BiblioSesi',
          debugShowCheckedModeBanner: false,

          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: modo,

          home: SplashPage(),

          routes: {
            '/login': (context) => LoginPage(),
            '/cadastro-usuario': (context) => CadastroUsuarioPage(),
            '/home': (context) => HomePage(),
            '/catalogo': (context) => CatalogoPage(),
            '/emprestimos': (context) => EmprestimosPage(),
            '/perfil': (context) => PerfilPage(),
            '/cadastro': (context) => CadastroLivro(),
            '/cadastro-livro': (context) => CadastroLivro(),
            '/administracao': (context) => const AdministracaoPage(),
          },
        );
      },
    );
  }
}
