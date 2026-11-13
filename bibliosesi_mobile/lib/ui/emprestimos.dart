
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../root/sessao.dart';

const String urlBase = 'https://bibliosesi.vercel.app';

const Color corPrincipal = Color(0xFF902222);

class EmprestimosPage extends StatefulWidget {
  const EmprestimosPage({super.key});

  @override
  State<EmprestimosPage> createState() => _EmprestimosPageState();
}

class _EmprestimosPageState extends State<EmprestimosPage> {
  List<Map<String, dynamic>> emprestimos = [];

  bool carregando = true;
  bool devolvendo = false;
  String? erro;

  @override
  void initState() {
    super.initState();
    carregarEmprestimos();
  }

  Map<String, String> get headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${Sessao.token ?? ''}',
      };

  Future<void> carregarEmprestimos() async {
    if (Sessao.token == null || Sessao.usuario == null) {
      if (!mounted) return;

      setState(() {
        carregando = false;
        erro = 'Faça login para visualizar seus empréstimos.';
      });
      return;
    }

    final usuarioId = Sessao.usuario!['id'];

    if (usuarioId == null) {
      if (!mounted) return;

      setState(() {
        carregando = false;
        erro = 'Não foi possível identificar seu usuário.';
      });
      return;
    }

    try {
      final resposta = await http.get(
        Uri.parse('$urlBase/emprestimos/listar/usuario/$usuarioId'),
        headers: headers,
      );

      if (resposta.statusCode == 200) {
        final dados = jsonDecode(resposta.body);

        if (dados is List) {
          emprestimos = dados
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        } else {
          emprestimos = [];
        }

        if (!mounted) return;

        setState(() {
          carregando = false;
          erro = null;
        });
      } else {
        throw Exception(
          'Erro ao carregar empréstimos: ${resposta.statusCode}',
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        carregando = false;
        erro = 'Não foi possível carregar seus empréstimos.';
      });
    }
  }

  Future<void> devolverEmprestimo(
    Map<String, dynamic> emprestimo,
  ) async {
    final id = emprestimo['id'];

    if (id == null) {
      mostrarMensagem('Não foi possível identificar o empréstimo.');
      return;
    }

    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: tema.cardColor,
        title: Text(
          'Devolver livro',
          style: TextStyle(color: cores.onSurface),
        ),
        content: Text(
          'Deseja realmente registrar a devolução deste livro?',
          style: TextStyle(color: cores.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancelar',
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: corPrincipal,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Devolver'),
          ),
        ],
      ),
    );

    if (confirmado != true || !mounted) return;

    setState(() {
      devolvendo = true;
    });

    try {
      final resposta = await http.put(
        Uri.parse('$urlBase/emprestimos/atualizar/$id'),
        headers: headers,
        body: jsonEncode({
          'devolvido': true,
        }),
      );

      if (resposta.statusCode == 200) {
        await carregarEmprestimos();

        if (!mounted) return;

        mostrarMensagem('Livro devolvido com sucesso!');
      } else {
        String mensagem = 'Não foi possível devolver o livro.';

        try {
          final dados = jsonDecode(resposta.body);

          if (dados is Map) {
            mensagem = dados['mensagem'] ?? mensagem;
          }
        } catch (_) {}

        mostrarMensagem(mensagem);
      }
    } catch (e) {
      mostrarMensagem('Erro de conexão ao devolver o livro.');
    } finally {
      if (mounted) {
        setState(() {
          devolvendo = false;
        });
      }
    }
  }

  void mostrarMensagem(String mensagem) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensagem),
        backgroundColor: corPrincipal,
      ),
    );
  }

  String formatarData(dynamic valor) {
    if (valor == null) return 'Data não informada';

    final data = DateTime.tryParse(valor.toString());

    if (data == null) return 'Data não informada';

    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');
    final ano = data.year.toString();

    return '$dia/$mes/$ano';
  }

  String tituloLivro(Map<String, dynamic> emprestimo) {
    final livro = emprestimo['livro'];

    if (livro is Map) {
      return livro['titulo']?.toString() ?? 'Livro sem título';
    }

    return 'Livro sem título';
  }

  String? imagemLivro(Map<String, dynamic> emprestimo) {
    final livro = emprestimo['livro'];

    if (livro is Map) {
      final imagem = livro['imagem']?.toString().trim();

      if (imagem != null && imagem.isNotEmpty && imagem != 'null') {
        return imagem;
      }
    }

    return null;
  }

  bool estaDevolvido(Map<String, dynamic> emprestimo) {
    return emprestimo['devolvido'] == true;
  }

  Widget construirImagemLivro(
    Map<String, dynamic> emprestimo,
  ) {
    final imagem = imagemLivro(emprestimo);
    final cores = Theme.of(context).colorScheme;

    return Container(
      width: 85,
      height: 115,
      decoration: BoxDecoration(
        color: corPrincipal.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: imagem == null
            ? Icon(
                Icons.menu_book_rounded,
                color: cores.onSurface,
                size: 38,
              )
            : Image.network(
                imagem,
                width: 85,
                height: 115,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Icon(
                    Icons.broken_image_outlined,
                    color: cores.onSurfaceVariant,
                    size: 38,
                  );
                },
              ),
      ),
    );
  }

  Widget construirEmprestimo(
    Map<String, dynamic> emprestimo,
  ) {
    final devolvido = estaDevolvido(emprestimo);
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tema.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: devolvido
              ? Colors.green.withValues(alpha: 0.3)
              : corPrincipal.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              construirImagemLivro(emprestimo),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tituloLivro(emprestimo),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: cores.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Empréstimo: ${formatarData(emprestimo['data_emprestimo'])}',
                      style: TextStyle(
                        color: cores.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Prazo: ${formatarData(emprestimo['data_devolucao'])}',
                      style: TextStyle(
                        color: cores.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: cores.outlineVariant),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                devolvido
                    ? Icons.check_circle
                    : Icons.access_time,
                color: devolvido ? Colors.green : Colors.orange,
                size: 18,
              ),
              const SizedBox(width: 7),
              Text(
                devolvido ? 'Devolvido' : 'Em posse',
                style: TextStyle(
                  color: devolvido ? Colors.green : Colors.orange,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              if (!devolvido)
                ElevatedButton.icon(
                  onPressed: devolvendo
                      ? null
                      : () => devolverEmprestimo(emprestimo),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: corPrincipal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  icon: const Icon(
                    Icons.assignment_return,
                    size: 17,
                  ),
                  label: const Text('Devolver'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget mensagemVazia(String mensagem) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tema.cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        mensagem,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: cores.onSurfaceVariant,
          fontSize: 14,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;

    final ativos = emprestimos
        .where((emprestimo) => !estaDevolvido(emprestimo))
        .toList();

    final historico = emprestimos
        .where((emprestimo) => estaDevolvido(emprestimo))
        .toList();

    return Scaffold(
      backgroundColor: tema.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: tema.scaffoldBackgroundColor,
        elevation: 0,
        iconTheme: IconThemeData(color: cores.onSurface),
        title: Text(
          'Meus empréstimos',
          style: TextStyle(
            color: cores.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            onPressed: carregarEmprestimos,
            icon: Icon(
              Icons.refresh,
              color: cores.onSurface,
            ),
            tooltip: 'Atualizar',
          ),
        ],
      ),
      body: carregando
          ? const Center(
              child: CircularProgressIndicator(
                color: corPrincipal,
              ),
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
                          color: corPrincipal,
                          size: 45,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          erro!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cores.onSurface,
                          ),
                        ),
                        const SizedBox(height: 15),
                        ElevatedButton(
                          onPressed: carregarEmprestimos,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: corPrincipal,
                          ),
                          child: const Text(
                            'Tentar novamente',
                            style: TextStyle(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: corPrincipal,
                  backgroundColor: tema.cardColor,
                  onRefresh: carregarEmprestimos,
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        'Em posse',
                        style: TextStyle(
                          color: cores.onSurface,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (ativos.isEmpty)
                        mensagemVazia(
                          'Você não possui livros emprestados.',
                        )
                      else
                        ...ativos.map(construirEmprestimo),
                      const SizedBox(height: 25),
                      Text(
                        'Histórico de empréstimos',
                        style: TextStyle(
                          color: cores.onSurface,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (historico.isEmpty)
                        mensagemVazia(
                          'Nenhum livro devolvido ainda.',
                        )
                      else
                        ...historico.map(construirEmprestimo),
                      const SizedBox(height: 25),
                      Text(
                        'Minhas reservas',
                        style: TextStyle(
                          color: cores.onSurface,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 14),
                      mensagemVazia(
                        'Não foi possível carregar reservas nesta tela.',
                      ),
                    ],
                  ),
                ),
    );
  }
}
