
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';

import '../root/sessao.dart';
import '../root/theme_controller.dart';

class PerfilPage extends StatefulWidget {
  final int? usuarioId;

  const PerfilPage({super.key, this.usuarioId});

  @override
  State<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends State<PerfilPage> {
  static const url = 'https://bibliosesi.vercel.app';

  static const vermelho = Color(0xFF822D2D);
  static const rosa = Color(0xFFE57373);

  // Cores que acompanham o tema selecionado
  Color get fundo => Theme.of(context).scaffoldBackgroundColor;
  Color get cartao => Theme.of(context).cardColor;
  Color get campoCor => Theme.of(context).colorScheme.surface;
  Color get texto => Theme.of(context).colorScheme.onSurface;

  Color get textoSecundario =>
      Theme.of(context).brightness == Brightness.dark
          ? Colors.white60
          : Colors.black54;

  Color get borda =>
      Theme.of(context).brightness == Brightness.dark
          ? Colors.white10
          : Colors.black12;

  String? token, erro;

  Map<String, dynamic>? usuario;
  Uint8List? fotoPerfil;

  bool carregando = true;
  bool salvando = false;

  List<Map<String, dynamic>> favoritos = [];
  List<Map<String, dynamic>> emprestimos = [];

  final nomeController = TextEditingController();
  final emailController = TextEditingController();
  final rmController = TextEditingController();

  int? get id =>
      int.tryParse('${widget.usuarioId ?? usuario?['id'] ?? ''}');

  // Identifica se o usuário é administrador
  bool get ehAdministrador {
    final funcao = usuario?['funcao']
        ?.toString()
        .trim()
        .toUpperCase();

    return funcao == 'ADM' ||
        funcao == 'ADMIN' ||
        funcao == 'ADMINISTRADOR';
  }

  String get chaveFoto => 'fotoPerfil_$id';

  int get emPosse =>
      emprestimos.where((e) => e['devolvido'] != true).length;

  Map<String, String> get headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  @override
  void initState() {
    super.initState();
    inicializar();
  }

  @override
  void dispose() {
    nomeController.dispose();
    emailController.dispose();
    rmController.dispose();
    super.dispose();
  }

  Future<void> inicializar() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      token = Sessao.token ?? prefs.getString('token');
      usuario = Sessao.usuario;

      if (usuario == null && prefs.getString('usuario') != null) {
        usuario = Map<String, dynamic>.from(
          jsonDecode(prefs.getString('usuario')!),
        );
      }

      if (id != null && prefs.getString(chaveFoto) != null) {
        fotoPerfil = base64Decode(prefs.getString(chaveFoto)!);
      }

      preencherCampos();
      await carregarDados();
    } catch (e) {
      if (mounted) {
        setState(() {
          erro = 'Não foi possível carregar seu perfil: $e';
          carregando = false;
        });
      }
    }
  }

  void preencherCampos() {
    nomeController.text = '${usuario?['nome'] ?? ''}';
    emailController.text = '${usuario?['email'] ?? ''}';
    rmController.text = '${usuario?['rm'] ?? ''}';
  }

  // CARREGAR DADOS DO PERFIL

  Future<void> carregarDados() async {
    if (!mounted) return;

    setState(() {
      carregando = true;
      erro = null;
    });

    try {
      if (id == null) {
        throw Exception('Usuário não identificado.');
      }

      final respostas = await Future.wait([
        http.get(
          Uri.parse('$url/usuarios/buscar/$id'),
          headers: headers,
        ),
        http.get(
          Uri.parse('$url/livros/listar'),
          headers: headers,
        ),
      ]).timeout(const Duration(seconds: 30));

      if (respostas.any(
        (r) => r.statusCode < 200 || r.statusCode >= 300,
      )) {
        throw Exception('Erro ao carregar informações do perfil.');
      }

      final dados = jsonDecode(respostas[0].body);

      final recebido = dados is Map
          ? dados['usuario'] ?? dados['data'] ?? dados
          : dados;

      if (recebido is Map) {
        usuario = Map<String, dynamic>.from(recebido);
        preencherCampos();

        Sessao.usuario = usuario;

        final prefs = await SharedPreferences.getInstance();

        await prefs.setString(
          'usuario',
          jsonEncode(usuario),
        );
      }

      final prefs = await SharedPreferences.getInstance();

      // ADM não possui curtidos no perfil.
      if (ehAdministrador) {
        favoritos = [];
      } else {
        final ids =
            prefs.getStringList('livrosFavoritados_$id') ?? [];

        final livros = jsonDecode(respostas[1].body);

        final listaLivros = livros is List
            ? livros
            : livros['livros'] ?? livros['data'] ?? [];

        favoritos = (listaLivros as List)
            .where((l) => ids.contains('${l['id']}'))
            .map((l) => Map<String, dynamic>.from(l))
            .toList();
      }

      // ADM não carrega empréstimos pessoais.
      if (ehAdministrador) {
        emprestimos = [];
      } else {
        final respostaEmprestimos = await http.get(
          Uri.parse('$url/emprestimos/listar/usuario/$id'),
          headers: headers,
        ).timeout(const Duration(seconds: 30));

        if (respostaEmprestimos.statusCode < 200 ||
            respostaEmprestimos.statusCode >= 300) {
          throw Exception('Erro ao carregar empréstimos.');
        }

        final emprestados = jsonDecode(respostaEmprestimos.body);

        final listaEmprestimos = emprestados is List
            ? emprestados
            : emprestados['emprestimos'] ??
                emprestados['data'] ??
                [];

        emprestimos = (listaEmprestimos as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }

      if (mounted) {
        setState(() => carregando = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          erro = e.toString().replaceFirst('Exception: ', '');
          carregando = false;
        });
      }
    }
  }

  // SELETOR DE TEMA

  Widget construirAparencia() {
    final escuro =
        AppThemeController.modo.value == ThemeMode.dark;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: cartao,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.palette_outlined, color: rosa),
              const SizedBox(width: 9),
              Text(
                'Aparência',
                style: TextStyle(
                  color: texto,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Escolha como deseja visualizar o aplicativo.',
            style: TextStyle(
              color: textoSecundario,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(
              escuro ? Icons.dark_mode : Icons.light_mode,
              color: rosa,
            ),
            title: Text(
              escuro ? 'Modo escuro' : 'Modo claro',
              style: TextStyle(
                color: texto,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              escuro
                  ? 'O tema escuro está ativado.'
                  : 'O tema claro está ativado.',
              style: TextStyle(color: textoSecundario),
            ),
            value: escuro,
            activeThumbColor: vermelho,
            onChanged: (valor) async {
              await AppThemeController.alternar(valor);
            },
          ),
        ],
      ),
    );
  }

  // FOTO DE PERFIL

  Future<void> escolherFoto() async {
    final imagem = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 75,
      maxWidth: 600,
    );

    if (imagem == null || !mounted) return;

    final bytes = await imagem.readAsBytes();

    final confirmar = await showDialog<bool>(
      // ignore: use_build_context_synchronously
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cartao,
        title: Text(
          'Alterar foto de perfil',
          style: TextStyle(color: texto),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipOval(
              child: Image.memory(
                bytes,
                width: 130,
                height: 130,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 15),
            Text(
              'Deseja salvar esta foto?',
              style: TextStyle(color: textoSecundario),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: vermelho,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );

    if (!mounted) return;

    if (confirmar == true && id != null) {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        chaveFoto,
        base64Encode(bytes),
      );

      setState(() => fotoPerfil = bytes);

      mensagem('Foto de perfil atualizada!');
    }
  }

  // SALVAR PERFIL

  Future<void> salvarPerfil() async {
    if (id == null) {
      return mensagem('Não foi possível identificar o usuário.');
    }

    if ([
      nomeController,
      emailController,
      rmController,
    ].any((c) => c.text.trim().isEmpty)) {
      return mensagem('Preencha todos os campos.');
    }

    setState(() => salvando = true);

    try {
      final resposta = await http.put(
        Uri.parse('$url/usuarios/atualizar/$id'),
        headers: headers,
        body: jsonEncode({
          'nome': nomeController.text.trim(),
          'email': emailController.text.trim(),
          'rm': rmController.text.trim(),
        }),
      ).timeout(const Duration(seconds: 30));

      if (resposta.statusCode < 200 ||
          resposta.statusCode >= 300) {
        throw Exception(
          'Erro ao atualizar perfil (HTTP ${resposta.statusCode}).',
        );
      }

      usuario ??= {};

      usuario!.addAll({
        'nome': nomeController.text.trim(),
        'email': emailController.text.trim(),
        'rm': rmController.text.trim(),
      });

      Sessao.usuario = usuario;

      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        'usuario',
        jsonEncode(usuario),
      );

      mensagem('Perfil atualizado com sucesso!');
    } catch (e) {
      mensagem(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => salvando = false);
      }
    }
  }

  void mensagem(String textoMensagem) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(textoMensagem),
          backgroundColor: vermelho,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  String dataFormatada(dynamic valor) {
    final data = DateTime.tryParse('$valor');

    if (data == null) return 'Não informada';

    return '${data.day.toString().padLeft(2, '0')}/'
        '${data.month.toString().padLeft(2, '0')}/'
        '${data.year}';
  }

  // CAPA DOS LIVROS

  Widget capa(
    Map<String, dynamic> livro, {
    double altura = 150,
  }) {
    final imagem = '${livro['imagem'] ?? ''}';

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: altura,
        width: double.infinity,
        color: campoCor,
        child: imagem.isEmpty
            ? Icon(
                Icons.menu_book,
                color: textoSecundario,
                size: 45,
              )
            : Image.network(
                imagem,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  Icons.broken_image_outlined,
                  color: textoSecundario,
                  size: 40,
                ),
              ),
      ),
    );
  }

  // CAMPOS DO PERFIL

  Widget campo(
    String titulo,
    TextEditingController controller,
    IconData icone,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        style: TextStyle(color: texto),
        decoration: InputDecoration(
          labelText: titulo,
          labelStyle: TextStyle(color: textoSecundario),
          prefixIcon: Icon(icone, color: rosa),
          filled: true,
          fillColor: campoCor,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  // CARD PRINCIPAL DO PERFIL

  Widget construirPerfil() => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: cartao,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borda),
        ),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: vermelho,
                  backgroundImage: fotoPerfil != null
                      ? MemoryImage(fotoPerfil!)
                      : null,
                  child: fotoPerfil == null
                      ? const Icon(
                          Icons.person,
                          color: Colors.white,
                          size: 52,
                        )
                      : null,
                ),
                Material(
                  color: vermelho,
                  shape: const CircleBorder(),
                  child: IconButton(
                    onPressed: escolherFoto,
                    tooltip: 'Editar foto',
                    icon: const Icon(
                      Icons.edit,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${usuario?['nome'] ?? 'Usuário'}',
              style: TextStyle(
                color: texto,
                fontSize: 21,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              ' ',
              style: TextStyle(color: rosa),
            ),
            Text(
              '${usuario?['funcao'] ?? 'ALUNO'}',
              style: const TextStyle(
                color: rosa,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 20),
            campo('Nome completo', nomeController, Icons.person_outline),
            campo('E-mail', emailController, Icons.email_outlined),
            campo('RM', rmController, Icons.badge_outlined),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: salvando ? null : salvarPerfil,
                style: ElevatedButton.styleFrom(
                  backgroundColor: vermelho,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                icon: salvando
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  salvando ? 'Salvando...' : 'Salvar alterações',
                ),
              ),
            ),
          ],
        ),
      );

  // ESTATÍSTICAS

  Widget estatistica(
    String titulo,
    int quantidade,
    IconData icone,
  ) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: 17,
            horizontal: 4,
          ),
          decoration: BoxDecoration(
            color: cartao,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borda),
          ),
          child: Column(
            children: [
              Icon(icone, color: rosa, size: 25),
              const SizedBox(height: 8),
              Text(
                '$quantidade',
                style: TextStyle(
                  color: texto,
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                titulo,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: textoSecundario,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      );

  // LIVROS FAVORITADOS

  Widget construirFavoritos() {
    if (favoritos.isEmpty) {
      return Card(
        color: cartao,
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Icon(
                Icons.favorite_border,
                color: textoSecundario,
                size: 42,
              ),
              const SizedBox(height: 10),
              Text(
                'Você ainda não curtiu nenhum livro.',
                textAlign: TextAlign.center,
                style: TextStyle(color: textoSecundario),
              ),
              const SizedBox(height: 5),
              Text(
                'Acesse o catálogo e favorite seus livros.',
                style: TextStyle(
                  color: textoSecundario,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: favoritos.length,
      gridDelegate:
          const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 190,
        mainAxisExtent: 265,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemBuilder: (context, index) {
        final livro = favoritos[index];

        return Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: cartao,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borda),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: capa(livro)),
              const SizedBox(height: 9),
              Text(
                '${livro['titulo'] ?? 'Sem título'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: texto,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${livro['autor'] ?? 'Autor não informado'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textoSecundario,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '',
                style: TextStyle(color: rosa),
              ),
              Text(
                '${livro['genero'] ?? 'Gênero não informado'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: rosa,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // HISTÓRICO DE EMPRÉSTIMOS

  Widget construirEmprestimo(
    Map<String, dynamic> emprestimo,
  ) {
    final livro = emprestimo['livro'] is Map
        ? Map<String, dynamic>.from(emprestimo['livro'])
        : <String, dynamic>{};

    final devolvido = emprestimo['devolvido'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cartao,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borda),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 65,
            child: capa(livro, altura: 90),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${livro['titulo'] ?? 'Livro'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: texto,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  'Empréstimo: ${dataFormatada(emprestimo['data_emprestimo'])}',
                  style: TextStyle(
                    color: textoSecundario,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Devolução: ${dataFormatada(emprestimo['data_devolucao'])}',
                  style: TextStyle(
                    color: textoSecundario,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  devolvido ? 'Devolvido' : 'Em sua posse',
                  style: TextStyle(
                    color: devolvido
                        ? Colors.green
                        : Colors.orange,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // TÍTULOS DAS SEÇÕES

  Widget secao(
    String titulo,
    IconData icone,
    Widget conteudo,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icone, color: rosa),
              const SizedBox(width: 8),
              Text(
                titulo,
                style: TextStyle(
                  color: texto,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          conteudo,
        ],
      );

  // TELA PRINCIPAL

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: fundo,
      appBar: AppBar(
        title: const Text('Meu perfil'),
        backgroundColor: vermelho,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: carregarDados,
            tooltip: 'Atualizar perfil',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: carregando
            ? const Center(
                child: CircularProgressIndicator(color: rosa),
              )
            : erro != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: Colors.grey,
                            size: 45,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            erro!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: texto),
                          ),
                          const SizedBox(height: 15),
                          ElevatedButton.icon(
                            onPressed: carregarDados,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Tentar novamente'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: carregarDados,
                    color: vermelho,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        construirPerfil(),

                        const SizedBox(height: 22),

                        // SELETOR DE MODO CLARO E ESCURO
                        construirAparencia(),

                        // SOMENTE ALUNOS POSSUEM BIBLIOTECA PESSOAL
                        if (!ehAdministrador) ...[
                          const SizedBox(height: 22),

                          secao(
                            'Minha biblioteca',
                            Icons.library_books,
                            Row(
                              children: [
                                estatistica(
                                  'Curtidos',
                                  favoritos.length,
                                  Icons.favorite,
                                ),
                                const SizedBox(width: 9),
                                estatistica(
                                  'Em posse',
                                  emPosse,
                                  Icons.menu_book,
                                ),
                                const SizedBox(width: 9),
                                estatistica(
                                  'Emprestados',
                                  emprestimos.length,
                                  Icons.book,
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 25),

                          secao(
                            'Livros curtidos',
                            Icons.favorite,
                            construirFavoritos(),
                          ),

                          // HISTÓRICO EXCLUSIVO DO ALUNO
                          const SizedBox(height: 25),

                          secao(
                            'Histórico de empréstimos',
                            Icons.menu_book,
                            emprestimos.isEmpty
                                ? Card(
                                    color: cartao,
                                    child: Padding(
                                      padding: const EdgeInsets.all(22),
                                      child: Text(
                                        'Você ainda não realizou empréstimos.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: textoSecundario,
                                        ),
                                      ),
                                    ),
                                  )
                                : Column(
                                    children: emprestimos
                                        .map(construirEmprestimo)
                                        .toList(),
                                  ),
                          ),
                        ],
                      ],
                    ),
                  ),
      ),
    );
  }
}
