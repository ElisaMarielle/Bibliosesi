
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class CatalogoPage extends StatefulWidget {
  const CatalogoPage({super.key});

  @override
  State<CatalogoPage> createState() => _CatalogoPageState();
}

class _CatalogoPageState extends State<CatalogoPage> {
  static const String urlBase = 'https://bibliosesi.vercel.app';

  final TextEditingController pesquisaController =
      TextEditingController();

  final List<String> generos = [
    'Todos',
    'Ação',
    'Aventura',
    'Crônicas',
    'Fantasia',
    'Ficção',
    'Ficção científica',
    'Poesia',
    'Romance',
    'Suspense',
    'Terror',
  ];

  List<Map<String, dynamic>> livros = [];
  Set<String> favoritos = {};

  String filtroSelecionado = 'Todos';
  String termoPesquisa = '';
  String? token;
  Map<String, dynamic>? usuario;

  bool carregando = true;
  String? erroCarregamento;

  @override
  void initState() {
    super.initState();
    inicializar();
  }

  @override
  void dispose() {
    pesquisaController.dispose();
    super.dispose();
  }

  Future<void> inicializar() async {
    final prefs = await SharedPreferences.getInstance();

    token = prefs.getString('token');

    final usuarioSalvo = prefs.getString('usuario');

    if (usuarioSalvo != null) {
      try {
        usuario = Map<String, dynamic>.from(
          jsonDecode(usuarioSalvo) as Map,
        );
      } catch (_) {
        usuario = null;
      }
    }

    final idUsuario = usuario?['id'];

    final chave = idUsuario != null
        ? 'livrosFavoritados_$idUsuario'
        : 'livrosFavoritados_visitante';

    favoritos = (prefs.getStringList(chave) ?? []).toSet();

    if (!mounted) return;

    setState(() {});

    await carregarLivros();
  }

  bool get ehAdministrador {
    final funcao = usuario?['funcao']?.toString().trim().toUpperCase();

    return funcao == 'ADM' ||
        funcao == 'ADMIN' ||
        funcao == 'ADMINISTRADOR';
  }

  Map<String, String> get headers => {
        'Accept': 'application/json',
        if (token != null && token!.isNotEmpty)
          'Authorization': 'Bearer $token',
      };

  Future<Map<String, dynamic>?> buscarDetalhesLivro(
    dynamic id,
  ) async {
    try {
      final resposta = await http
          .get(
            Uri.parse('$urlBase/livros/buscar/$id'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));

      if (resposta.statusCode != 200) return null;

      final dados = jsonDecode(resposta.body);

      if (dados is Map) {
        return Map<String, dynamic>.from(dados);
      }
    } catch (_) {}

    return null;
  }

  Future<void> carregarLivros() async {
    if (mounted) {
      setState(() {
        carregando = true;
        erroCarregamento = null;
      });
    }

    try {
      final resposta = await http
          .get(
            Uri.parse('$urlBase/livros/listar'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));

      if (resposta.statusCode < 200 ||
          resposta.statusCode >= 300) {
        throw Exception(
          'Erro ao carregar livros: HTTP ${resposta.statusCode}.',
        );
      }

      final dados = jsonDecode(resposta.body);

      dynamic listaRecebida = dados;

      if (dados is Map<String, dynamic>) {
        listaRecebida = dados['livros'] ?? dados['data'];
      }

      if (listaRecebida is! List) {
        throw Exception(
          'A resposta da API não contém uma lista de livros.',
        );
      }

      final resultado = <Map<String, dynamic>>[];

      for (final item in listaRecebida) {
        if (item is Map) {
          resultado.add(Map<String, dynamic>.from(item));
        }
      }

      // O endpoint /livros/listar não traz os empréstimos.
      // Por isso, consultamos os detalhes de cada livro.
      await Future.wait(
        resultado.map((livro) async {
          final detalhes = await buscarDetalhesLivro(livro['id']);

          if (detalhes != null) {
            livro['emprestimos'] = detalhes['emprestimos'] ?? [];
          } else {
            livro['emprestimos'] ??= [];
          }
        }),
      );

      if (!mounted) return;

      setState(() {
        livros = resultado;
        carregando = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        carregando = false;
        erroCarregamento =
            e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  List<Map<String, dynamic>> get livrosFiltrados {
    final termo = termoPesquisa.trim().toLowerCase();

    return livros.where((livro) {
      final titulo = '${livro['titulo'] ?? ''}';
      final autor = '${livro['autor'] ?? ''}';
      final descricao = '${livro['descricao'] ?? ''}';
      final publicacao = '${livro['publicacao'] ?? ''}';
      final genero = '${livro['genero'] ?? ''}';

      final correspondePesquisa = [
        titulo,
        autor,
        descricao,
        publicacao,
        genero,
        '${livro['editora'] ?? ''}',
      ].any((texto) => texto.toLowerCase().contains(termo));

      final listaGeneros = genero
          .split(',')
          .map((g) => g.trim().toLowerCase())
          .toList();

      final correspondeFiltro =
          filtroSelecionado == 'Todos' ||
          (filtroSelecionado == 'Favoritados'
              ? favoritos.contains('${livro['id']}')
              : listaGeneros.contains(
                  filtroSelecionado.toLowerCase(),
                ));

      return correspondePesquisa && correspondeFiltro;
    }).toList();
  }

  // Um empréstimo continua ativo até devolvido == true.
  // A data de vencimento não libera o livro automaticamente.
  bool estaEmprestado(Map<String, dynamic> livro) {
    final emprestimos = livro['emprestimos'];

    if (emprestimos is! List || emprestimos.isEmpty) {
      return false;
    }

    return emprestimos.any((item) {
      if (item is! Map) return false;
      return item['devolvido'] != true;
    });
  }

  Future<bool> usuarioJaTemLivro(int livroId) async {
    final usuarioId = usuario?['id'];

    if (usuarioId == null || token == null || token!.isEmpty) {
      throw Exception(
        'Não foi possível identificar sua sessão.',
      );
    }

    final resposta = await http
        .get(
          Uri.parse(
            '$urlBase/emprestimos/listar/usuario/$usuarioId',
          ),
          headers: headers,
        )
        .timeout(const Duration(seconds: 30));

    if (resposta.statusCode != 200) {
      throw Exception(
        'Não foi possível verificar seus empréstimos. '
        'HTTP ${resposta.statusCode}.',
      );
    }

    final dados = jsonDecode(resposta.body);

    if (dados is! List) {
      throw Exception(
        'Resposta inválida ao consultar empréstimos.',
      );
    }

    return dados.any((item) {
      if (item is! Map) return false;

      final emprestimo = Map<String, dynamic>.from(item);
      final livroEmprestado = emprestimo['livro'];

      final idLivroEmprestado =
          emprestimo['livroId'] ??
          (livroEmprestado is Map
              ? livroEmprestado['id']
              : null);

      return idLivroEmprestado != null &&
          idLivroEmprestado.toString() == livroId.toString() &&
          emprestimo['devolvido'] != true;
    });
  }

  Future<void> alternarFavorito(
    Map<String, dynamic> livro,
  ) async {
    final id = '${livro['id']}';

    setState(() {
      if (favoritos.contains(id)) {
        favoritos.remove(id);
      } else {
        favoritos.add(id);
      }
    });

    final prefs = await SharedPreferences.getInstance();
    final idUsuario = usuario?['id'];

    final chave = idUsuario != null
        ? 'livrosFavoritados_$idUsuario'
        : 'livrosFavoritados_visitante';

    await prefs.setStringList(chave, favoritos.toList());
  }

  void abrirCadastro() {
    if (!ehAdministrador) {
      mensagem(
        'Somente administradores podem cadastrar livros.',
      );
      return;
    }

    Navigator.pushNamed(context, '/cadastro').then((_) {
      carregarLivros();
    });
  }

  void mensagem(String texto) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          backgroundColor: const Color(0xFF902222),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> emprestar(
    Map<String, dynamic> livro,
  ) async {
    if (ehAdministrador) {
      mensagem('Somente alunos podem realizar empréstimos.');
      return;
    }

    final idLivro = int.tryParse('${livro['id']}');
    final idUsuario = int.tryParse('${usuario?['id']}');

    if (token == null || token!.isEmpty) {
      mensagem(
        'Sua sessão expirou. Faça login novamente.',
      );
      return;
    }

    if (idLivro == null || idUsuario == null) {
      mensagem(
        'Não foi possível identificar o livro ou o usuário.',
      );
      return;
    }

    // Atualiza a situação do livro antes de emprestar.
    final detalhes = await buscarDetalhesLivro(idLivro);

    if (!mounted) return;

    if (detalhes == null) {
      mensagem(
        'Não foi possível verificar a disponibilidade do livro.',
      );
      return;
    }

    livro['emprestimos'] = detalhes['emprestimos'] ?? [];

    if (estaEmprestado(livro)) {
      setState(() {});
      mensagem('Este livro já está emprestado.');
      return;
    }

    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: tema.cardColor,
        title: Text(
          'Confirmar empréstimo',
          style: TextStyle(color: cores.onSurface),
        ),
        content: Text(
          'Deseja emprestar "${livro['titulo']}"?',
          style: TextStyle(
            color: cores.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF902222),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Emprestar'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    try {
      // Verifica novamente se o aluno já possui esse livro.
      final jaPossui = await usuarioJaTemLivro(idLivro);

      if (!mounted) return;

      if (jaPossui) {
        mensagem(
          'Você já possui um empréstimo deste livro.',
        );
        return;
      }

      // Verifica novamente a disponibilidade global.
      final detalhesAtuais = await buscarDetalhesLivro(idLivro);

      if (!mounted) return;

      if (detalhesAtuais == null) {
        mensagem(
          'Não foi possível confirmar a disponibilidade do livro.',
        );
        return;
      }

      livro['emprestimos'] =
          detalhesAtuais['emprestimos'] ?? [];

      if (estaEmprestado(livro)) {
        setState(() {});
        mensagem('Este livro acabou de ser emprestado por outra pessoa.');
        return;
      }

      final resposta = await http
          .post(
            Uri.parse('$urlBase/emprestimos/cadastrar'),
            headers: {
              ...headers,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'usuarioId': idUsuario,
              'livroId': idLivro,
            }),
          )
          .timeout(const Duration(seconds: 30));

      dynamic dados;

      try {
        dados = jsonDecode(resposta.body);
      } catch (_) {
        dados = null;
      }

      if (resposta.statusCode < 200 ||
          resposta.statusCode >= 300) {
        final detalhe = dados is Map
            ? dados['mensagem'] ?? dados['message']
            : null;

        throw Exception(
          detalhe?.toString() ??
              'Não foi possível realizar o empréstimo '
                  '(HTTP ${resposta.statusCode}).',
        );
      }

      if (!mounted) return;

      Navigator.pop(context);

      mensagem('Empréstimo realizado com sucesso!');

      await carregarLivros();
    } catch (e) {
      mensagem(
        e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> excluirLivro(
    Map<String, dynamic> livro,
  ) async {
    if (!ehAdministrador) {
      mensagem(
        'Você não tem permissão para excluir livros.',
      );
      return;
    }

    final id = livro['id'];

    if (id == null) {
      mensagem(
        'Não foi possível identificar o livro.',
      );
      return;
    }

    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: tema.cardColor,
        title: Text(
          'Excluir livro',
          style: TextStyle(color: cores.onSurface),
        ),
        content: Text(
          'Deseja realmente excluir "${livro['titulo']}"?',
          style: TextStyle(
            color: cores.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade800,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    try {
      final resposta = await http.delete(
        Uri.parse('$urlBase/livros/excluir/$id'),
        headers: headers,
      );

      if (resposta.statusCode < 200 ||
          resposta.statusCode >= 300) {
        throw Exception(
          'Erro ao excluir livro: HTTP ${resposta.statusCode}.',
        );
      }

      final idFavorito = '$id';

      if (favoritos.contains(idFavorito)) {
        favoritos.remove(idFavorito);

        final prefs = await SharedPreferences.getInstance();
        final idUsuario = usuario?['id'];

        final chave = idUsuario != null
            ? 'livrosFavoritados_$idUsuario'
            : 'livrosFavoritados_visitante';

        await prefs.setStringList(
          chave,
          favoritos.toList(),
        );
      }

      if (!mounted) return;

      Navigator.pop(context);

      mensagem('Livro excluído com sucesso.');

      await carregarLivros();
    } catch (e) {
      mensagem(
        e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<List<Map<String, dynamic>>> carregarComentarios(
    dynamic livroId,
  ) async {
    final resposta = await http
        .get(
          Uri.parse('$urlBase/feedbacks/listar?livroId=$livroId'),
          headers: headers,
        )
        .timeout(const Duration(seconds: 30));

    if (resposta.statusCode != 200) {
      throw Exception('Não foi possível carregar os comentários.');
    }

    final dados = jsonDecode(resposta.body);

    if (dados is! List) {
      throw Exception('Resposta inválida ao carregar comentários.');
    }

    return dados
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> cadastrarComentario({
    required dynamic livroId,
    required String comentario,
    required int nota,
  }) async {
    final usuarioId = usuario?['id'];

    if (usuarioId == null || token == null || token!.isEmpty) {
      throw Exception('Faça login para comentar.');
    }

    final resposta = await http
        .post(
          Uri.parse('$urlBase/feedbacks/cadastrar'),
          headers: {
            ...headers,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'usuarioId': int.parse(usuarioId.toString()),
            'livroId': int.parse(livroId.toString()),
            'comentario': comentario.trim(),
            'nota': nota,
          }),
        )
        .timeout(const Duration(seconds: 30));

    if (resposta.statusCode < 200 ||
        resposta.statusCode >= 300) {
      String erro = 'Não foi possível enviar seu comentário.';

      try {
        final dados = jsonDecode(resposta.body);
        if (dados is Map && dados['mensagem'] != null) {
          erro = dados['mensagem'].toString();
        }
      } catch (_) {}

      throw Exception(erro);
    }
  }

  Widget construirCapa(
    Map<String, dynamic> livro, {
    double altura = 190,
  }) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final imagem = '${livro['imagem'] ?? ''}'.trim();

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: altura,
        width: double.infinity,
        color: tema.colorScheme.surfaceContainerHighest,
        child: imagem.isEmpty
            ? Icon(
                Icons.menu_book_rounded,
                size: 60,
                color: cores.onSurfaceVariant,
              )
            : Image.network(
                imagem,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 50,
                    color: cores.onSurfaceVariant,
                  ),
                ),
              ),
      ),
    );
  }

  void abrirDetalhes(Map<String, dynamic> livro) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final idLivro = livro['id'];

    final comentarioController = TextEditingController();
    int notaSelecionada = 5;
    bool enviandoComentario = false;

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, atualizarModal) {
            final emprestado = estaEmprestado(livro);
            final favoritado =
                favoritos.contains('${livro['id']}');

            return Dialog(
              backgroundColor: tema.cardColor,
              insetPadding: const EdgeInsets.all(16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        onPressed: () {
                          comentarioController.dispose();
                          Navigator.pop(dialogContext);
                        },
                        icon: Icon(
                          Icons.close,
                          color: cores.onSurfaceVariant,
                        ),
                      ),
                    ),

                    Center(
                      child: SizedBox(
                        width: 170,
                        child: construirCapa(
                          livro,
                          altura: 220,
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    Text(
                      '${livro['titulo'] ?? 'Sem título'}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: cores.onSurface,
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    Text(
                      '${livro['descricao'] ?? 'Sem descrição disponível.'}',
                      style: TextStyle(
                        color: cores.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 16),

                    detalheTexto('Autor', livro['autor']),
                    detalheTexto('Publicação', livro['publicacao']),
                    detalheTexto('Editora', livro['editora']),
                    detalheTexto('Gênero', livro['genero']),

                    const SizedBox(height: 12),

                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: emprestado
                            ? Colors.orange.withValues(alpha: 0.15)
                            : Colors.green.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        emprestado ? 'Emprestado' : 'Disponível',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: emprestado
                              ? Colors.orange
                              : Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            await alternarFavorito(livro);
                            atualizarModal(() {});
                          },
                          icon: Icon(
                            favoritado
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: favoritado
                                ? Colors.pinkAccent
                                : cores.onSurfaceVariant,
                          ),
                          label: Text(
                            favoritado ? 'Favoritado' : 'Favoritar',
                          ),
                        ),

                        if (!ehAdministrador)
                          ElevatedButton.icon(
                            onPressed: emprestado
                                ? null
                                : () => emprestar(livro),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF902222),
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(
                              Icons.bookmark_add_outlined,
                            ),
                            label: Text(
                              emprestado ? 'Indisponível' : 'Emprestar',
                            ),
                          ),

                        if (ehAdministrador)
                          OutlinedButton.icon(
                            onPressed: () => excluirLivro(livro),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.redAccent,
                            ),
                            label: const Text('Excluir'),
                          ),
                      ],
                    ),

                    const SizedBox(height: 24),
                    Divider(color: cores.outlineVariant),
                    const SizedBox(height: 12),

                    Text(
                      'Comentários e avaliações',
                      style: TextStyle(
                        color: cores.onSurface,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: carregarComentarios(idLivro),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Padding(
                            padding: EdgeInsets.all(18),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: Color(0xFF902222),
                              ),
                            ),
                          );
                        }

                        if (snapshot.hasError) {
                          return Text(
                            'Não foi possível carregar os comentários.',
                            style: TextStyle(
                              color: cores.onSurfaceVariant,
                            ),
                          );
                        }

                        final comentarios = snapshot.data ?? [];

                        if (comentarios.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            child: Text(
                              'Este livro ainda não possui comentários.',
                              style: TextStyle(
                                color: cores.onSurfaceVariant,
                              ),
                            ),
                          );
                        }

                        return Column(
                          children: comentarios.map((item) {
                            final pessoa = item['usuario'];
                            final nome = pessoa is Map
                                ? pessoa['nome']?.toString() ?? 'Aluno'
                                : 'Aluno';

                            final texto =
                                item['comentario']?.toString() ?? '';

                            final nota =
                                int.tryParse('${item['nota']}') ?? 0;

                            return Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: cores.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    nome,
                                    style: TextStyle(
                                      color: cores.onSurface,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: List.generate(
                                      5,
                                      (index) => Icon(
                                        index < nota
                                            ? Icons.star
                                            : Icons.star_border,
                                        color: Colors.amber,
                                        size: 19,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    texto,
                                    style: TextStyle(
                                      color: cores.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    Text(
                      'Deixe sua avaliação',
                      style: TextStyle(
                        color: cores.onSurface,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Row(
                      children: [
                        Text(
                          'Nota:',
                          style: TextStyle(
                            color: cores.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ...List.generate(
                          5,
                          (index) => IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              atualizarModal(() {
                                notaSelecionada = index + 1;
                              });
                            },
                            icon: Icon(
                              index < notaSelecionada
                                  ? Icons.star
                                  : Icons.star_border,
                              color: Colors.amber,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 8),

                    TextField(
                      controller: comentarioController,
                      maxLines: 3,
                      maxLength: 500,
                      style: TextStyle(color: cores.onSurface),
                      decoration: InputDecoration(
                        hintText: 'Escreva seu comentário...',
                        hintStyle: TextStyle(
                          color: cores.onSurfaceVariant,
                        ),
                        filled: true,
                        fillColor: cores.surfaceContainerHighest,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    ElevatedButton.icon(
                      onPressed: enviandoComentario
                          ? null
                          : () async {
                              final texto =
                                  comentarioController.text.trim();

                              if (texto.isEmpty) {
                                mensagem(
                                  'Digite um comentário antes de enviar.',
                                );
                                return;
                              }

                              atualizarModal(() {
                                enviandoComentario = true;
                              });

                              try {
                                await cadastrarComentario(
                                  livroId: idLivro,
                                  comentario: texto,
                                  nota: notaSelecionada,
                                );

                                comentarioController.clear();

                                if (!mounted) return;

                                atualizarModal(() {
                                  enviandoComentario = false;
                                });

                                mensagem(
                                  'Comentário enviado com sucesso!',
                                );

                                // Fecha e abre novamente os detalhes
                                // para atualizar a lista de comentários.
                                // ignore: use_build_context_synchronously
                                Navigator.pop(dialogContext);

                                abrirDetalhes(livro);
                              } catch (e) {
                                atualizarModal(() {
                                  enviandoComentario = false;
                                });

                                mensagem(
                                  e.toString().replaceFirst(
                                        'Exception: ',
                                        '',
                                      ),
                                );
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF902222),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          vertical: 13,
                        ),
                      ),
                      icon: enviandoComentario
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send),
                      label: Text(
                        enviandoComentario
                            ? 'Enviando...'
                            : 'Enviar comentário',
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget detalheTexto(String titulo, dynamic valor) {
    final cores = Theme.of(context).colorScheme;

    final texto = valor?.toString().trim() ?? '';

    if (texto.isEmpty || texto == 'null') {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        '$titulo: $texto',
        style: TextStyle(
          color: cores.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final lista = livrosFiltrados;

    return Scaffold(
      backgroundColor: tema.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: tema.appBarTheme.backgroundColor,
        foregroundColor: tema.appBarTheme.foregroundColor,
        title: const Text('Catálogo'),
        actions: [
          IconButton(
            onPressed: carregarLivros,
            tooltip: 'Atualizar catálogo',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),

      floatingActionButton: ehAdministrador
          ? FloatingActionButton.extended(
              onPressed: abrirCadastro,
              backgroundColor: const Color(0xFF902222),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Adicionar livro'),
            )
          : null,

      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
              child: TextField(
                controller: pesquisaController,
                onChanged: (valor) {
                  setState(() {
                    termoPesquisa = valor;
                  });
                },
                style: TextStyle(color: cores.onSurface),
                decoration: InputDecoration(
                  hintText: 'Pesquise título, autor, ano...',
                  hintStyle: TextStyle(
                    color: cores.onSurfaceVariant,
                  ),
                  prefixIcon: const Icon(
                    Icons.search,
                    color: Color(0xFFE57373),
                  ),
                  suffixIcon: termoPesquisa.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            pesquisaController.clear();
                            setState(() {
                              termoPesquisa = '';
                            });
                          },
                          icon: Icon(
                            Icons.close,
                            color: cores.onSurfaceVariant,
                          ),
                        ),
                  filled: true,
                  fillColor: tema.cardColor,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.filter_list,
                    color: Color(0xFFE57373),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: filtroSelecionado,
                      dropdownColor: tema.cardColor,
                      style: TextStyle(color: cores.onSurface),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: tema.cardColor,
                        contentPadding:
                            const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'Todos',
                          child: Text('Todos os livros'),
                        ),
                        const DropdownMenuItem(
                          value: 'Favoritados',
                          child: Text('Favoritados'),
                        ),
                        ...generos.skip(1).map(
                          (genero) => DropdownMenuItem(
                            value: genero,
                            child: Text(genero),
                          ),
                        ),
                      ],
                      onChanged: (valor) {
                        if (valor == null) return;
                        setState(() {
                          filtroSelecionado = valor;
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),

            Expanded(
              child: Builder(
                builder: (context) {
                  if (carregando) {
                    return const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFFE57373),
                      ),
                    );
                  }

                  if (erroCarregamento != null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.cloud_off_outlined,
                              size: 54,
                              color: cores.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              erroCarregamento!,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: cores.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 18),
                            ElevatedButton.icon(
                              onPressed: carregarLivros,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Tentar novamente'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (lista.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.menu_book_outlined,
                              size: 60,
                              color: cores.onSurfaceVariant,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              livros.isEmpty
                                  ? 'Nenhum livro cadastrado.'
                                  : 'Nenhum livro encontrado.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: cores.onSurfaceVariant,
                                fontSize: 16,
                              ),
                            ),
                            if (ehAdministrador && livros.isEmpty) ...[
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: abrirCadastro,
                                icon: const Icon(Icons.add),
                                label: const Text(
                                  'Cadastrar primeiro livro',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: carregarLivros,
                    color: const Color(0xFF902222),
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        14,
                        4,
                        14,
                        90,
                      ),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 230,
                        mainAxisExtent: 335,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: lista.length,
                      itemBuilder: (context, index) {
                        final livro = lista[index];

                        final favoritado =
                            favoritos.contains('${livro['id']}');

                        final emprestado = estaEmprestado(livro);

                        return InkWell(
                          onTap: () => abrirDetalhes(livro),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: tema.cardColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: cores.outlineVariant,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: Stack(
                                    children: [
                                      Positioned.fill(
                                        child: construirCapa(livro),
                                      ),
                                      Positioned(
                                        top: 5,
                                        right: 5,
                                        child: Material(
                                          color: Colors.black54,
                                          shape: const CircleBorder(),
                                          child: IconButton(
                                            visualDensity:
                                                VisualDensity.compact,
                                            onPressed: () =>
                                                alternarFavorito(livro),
                                            icon: Icon(
                                              favoritado
                                                  ? Icons.favorite
                                                  : Icons.favorite_border,
                                              color: favoritado
                                                  ? Colors.pinkAccent
                                                  : Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                const SizedBox(height: 10),

                                Text(
                                  '${livro['titulo'] ?? 'Sem título'}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: cores.onSurface,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                const SizedBox(height: 4),

                                Text(
                                  '${livro['autor'] ?? 'Autor não informado'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: cores.onSurfaceVariant,
                                    fontSize: 12,
                                  ),
                                ),

                                const SizedBox(height: 8),

                                Row(
                                  children: [
                                    Icon(
                                      Icons.circle,
                                      size: 9,
                                      color: emprestado
                                          ? Colors.orange
                                          : Colors.green,
                                    ),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        emprestado
                                            ? 'Emprestado'
                                            : 'Disponível',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: emprestado
                                              ? Colors.orange
                                              : Colors.green,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.open_in_new,
                                      color: cores.onSurfaceVariant,
                                      size: 16,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
