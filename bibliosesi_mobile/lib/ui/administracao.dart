
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../root/sessao.dart';

class AdministracaoPage extends StatefulWidget {
  const AdministracaoPage({super.key});

  @override
  State<AdministracaoPage> createState() => _AdministracaoPageState();
}

class _AdministracaoPageState extends State<AdministracaoPage> {
  static const String urlBase = 'https://bibliosesi.vercel.app';

  static const Color vermelho = Color(0xFF902222);

  String? token;
  Map<String, dynamic>? usuarioAtual;

  List<Map<String, dynamic>> emprestimos = [];
  List<Map<String, dynamic>> usuarios = [];

  bool carregando = true;
  bool atualizando = false;

  String buscaEmprestimo = '';
  String buscaUsuario = '';

  bool get ehAdministrador {
    final funcao = usuarioAtual?['funcao']
        ?.toString()
        .trim()
        .toUpperCase();

    return funcao == 'ADM' ||
        funcao == 'ADMIN' ||
        funcao == 'ADMINISTRADOR';
  }

  int get totalAtivos {
    return emprestimos.where((e) => e['devolvido'] != true).length;
  }

  int get totalAtrasados {
    final agora = DateTime.now();

    return emprestimos.where((e) {
      if (e['devolvido'] == true) return false;

      final data = DateTime.tryParse(
        e['data_devolucao']?.toString() ?? '',
      );

      if (data == null) return false;

      return DateTime(data.year, data.month, data.day)
          .isBefore(DateTime(agora.year, agora.month, agora.day));
    }).length;
  }

  @override
  void initState() {
    super.initState();
    carregarAdmin();
  }

  Future<void> carregarAdmin() async {
    if (atualizando) return;

    setState(() {
      atualizando = true;
      carregando = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();

      token = prefs.getString('token');

      final usuarioSalvo = prefs.getString('usuario');

      if (usuarioSalvo != null) {
        usuarioAtual = Map<String, dynamic>.from(
          jsonDecode(usuarioSalvo),
        );
      } else {
        usuarioAtual = Sessao.usuario;
      }

      if (!ehAdministrador || token == null || token!.isEmpty) {
        throw Exception(
          'Esta página é exclusiva para administradores.',
        );
      }

      final resultados = await Future.wait([
        requisicao('/emprestimos/listar'),
        requisicao('/usuarios/listar'),
      ]);

      if (!mounted) return;

      emprestimos = converterLista(resultados[0]);
      usuarios = converterLista(resultados[1]);
    } catch (e) {
      if (mounted) {
        mensagem(e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() {
          carregando = false;
          atualizando = false;
        });
      }
    }
  }

  Future<dynamic> requisicao(
    String rota, {
    String metodo = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$urlBase$rota');

    await http
        .Request(metodo, uri)
        .send()
        .timeout(const Duration(seconds: 30));

    final request = http.Request(metodo, uri);

    request.headers.addAll({
      'Accept': 'application/json',
      'Authorization': 'Bearer ${token ?? ''}',
    });

    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final retorno = await request.send().timeout(
      const Duration(seconds: 30),
    );

    final respostaFinal = await http.Response.fromStream(retorno);

    dynamic dados;

    try {
      dados = jsonDecode(respostaFinal.body);
    } catch (_) {
      dados = {};
    }

    if (respostaFinal.statusCode < 200 ||
        respostaFinal.statusCode >= 300) {
      final erro = dados is Map
          ? dados['mensagem'] ?? dados['erro']
          : null;

      throw Exception(
        erro?.toString() ??
            'Erro HTTP ${respostaFinal.statusCode}',
      );
    }

    return dados;
  }

  List<Map<String, dynamic>> converterLista(dynamic dados) {
    if (dados is List) {
      return dados
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    if (dados is Map) {
      final lista = dados['emprestimos'] ??
          dados['usuarios'] ??
          dados['dados'] ??
          dados['resultado'];

      if (lista is List) {
        return lista
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }

    return [];
  }

  void mensagem(String texto) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: vermelho,
      ),
    );
  }

  String dataBR(dynamic valor) {
    if (valor == null || valor.toString().isEmpty) {
      return '—';
    }

    final data = DateTime.tryParse(valor.toString());

    if (data == null) return '—';

    return '${data.day.toString().padLeft(2, '0')}/'
        '${data.month.toString().padLeft(2, '0')}/'
        '${data.year}';
  }

  DateTime? converterData(dynamic valor) {
    if (valor == null) return null;
    return DateTime.tryParse(valor.toString());
  }

  bool estaAtrasado(Map<String, dynamic> e) {
    if (e['devolvido'] == true) return false;

    final data = converterData(e['data_devolucao']);

    if (data == null) return false;

    final hoje = DateTime.now();

    return DateTime(data.year, data.month, data.day)
        .isBefore(DateTime(hoje.year, hoje.month, hoje.day));
  }

  String nomeLivro(Map<String, dynamic> e) {
    final livro = e['livro'];

    if (livro is Map) {
      return livro['titulo']?.toString() ?? 'Livro sem título';
    }

    return 'Livro sem título';
  }

  String nomeUsuario(Map<String, dynamic> e) {
    final usuario = e['usuario'];

    if (usuario is Map) {
      return usuario['nome']?.toString() ?? 'Usuário';
    }

    return 'Usuário';
  }

  String rmUsuario(Map<String, dynamic> e) {
    final usuario = e['usuario'];

    if (usuario is Map) {
      return usuario['rm']?.toString() ?? '—';
    }

    return '—';
  }

  // REGISTRAR DEVOLUÇÃO, REABRIR OU ALTERAR PRAZO

  Future<void> acaoEmprestimo(
    Map<String, dynamic> emprestimo,
    String acao,
  ) async {
    final id = emprestimo['id'];

    if (id == null) {
      mensagem('Não foi possível identificar o empréstimo.');
      return;
    }

    Map<String, dynamic> body = {};

    if (acao == 'devolver') {
      final confirmar = await confirmarAcao(
        'Registrar devolução',
        'Confirmar a devolução de "${nomeLivro(emprestimo)}"?',
      );

      if (!confirmar) return;

      body = {'devolvido': true};
    } else if (acao == 'reabrir') {
      final confirmar = await confirmarAcao(
        'Reabrir empréstimo',
        'O prazo será reiniciado para 14 dias a partir de hoje. Deseja continuar?',
      );

      if (!confirmar) return;

      final hoje = DateTime.now();

      final prazo = hoje.add(const Duration(days: 14));

      body = {
        'devolvido': false,
        'data_emprestimo': hoje.toIso8601String(),
        'data_devolucao': prazo.toIso8601String(),
      };
    } else if (acao == 'prazo') {
      final dataAtual = converterData(
        emprestimo['data_devolucao'],
      );

      final selecionada = await showDatePicker(
        context: context,
        initialDate: dataAtual ?? DateTime.now().add(
          const Duration(days: 14),
        ),
        firstDate: DateTime(2020),
        lastDate: DateTime(2100),
        helpText: 'Nova data de devolução',
        cancelText: 'Cancelar',
        confirmText: 'Salvar',
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: vermelho,
              ),
            ),
            child: child!,
          );
        },
      );

      if (selecionada == null) return;

      body = {
        'data_devolucao': DateTime(
          selecionada.year,
          selecionada.month,
          selecionada.day,
        ).toIso8601String(),
      };
    }

    try {
      await requisicao(
        '/emprestimos/atualizar/$id',
        metodo: 'PUT',
        body: body,
      );

      mensagem('Empréstimo atualizado com sucesso!');

      await recarregarDados();
    } catch (e) {
      mensagem(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<bool> confirmarAcao(
    String titulo,
    String descricao,
  ) async {
    final resultado = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(titulo),
          content: Text(descricao),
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
              child: const Text('Confirmar'),
            ),
          ],
        );
      },
    );

    return resultado == true;
  }

  // ALTERAR PERFIL DO USUÁRIO

  Future<void> alterarPerfil(
    Map<String, dynamic> usuario,
  ) async {
    final funcaoAtual = usuario['funcao']?.toString() ?? 'ALUNO';

    String funcaoSelecionada = funcaoAtual;

    final resultado = await showDialog<String>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, atualizarDialogo) {
            return AlertDialog(
              title: const Text('Alterar perfil'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(usuario['nome']?.toString() ?? ''),
                  const SizedBox(height: 15),
                  DropdownButtonFormField<String>(
                    initialValue: funcaoSelecionada,
                    decoration: const InputDecoration(
                      labelText: 'Função',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'ALUNO',
                        child: Text('Aluno'),
                      ),
                      DropdownMenuItem(
                        value: 'ADM',
                        child: Text('Administrador'),
                      ),
                    ],
                    onChanged: (valor) {
                      if (valor != null) {
                        atualizarDialogo(() {
                          funcaoSelecionada = valor;
                        });
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: vermelho,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    Navigator.pop(context, funcaoSelecionada);
                  },
                  child: const Text('Salvar'),
                ),
              ],
            );
          },
        );
      },
    );

    if (resultado == null) return;

    final idUsuario = usuario['id'];

    if (idUsuario == null) return;

    final idAtual = usuarioAtual?['id'];

    if (idAtual.toString() == idUsuario.toString() &&
        resultado != 'ADM') {
      mensagem(
        'Você não pode remover seu próprio acesso administrativo.',
      );
      return;
    }

    try {
      await requisicao(
        '/usuarios/atualizar/$idUsuario',
        metodo: 'PUT',
        body: {'funcao': resultado},
      );

      mensagem('Perfil atualizado com sucesso!');

      await recarregarDados();
    } catch (e) {
      mensagem(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  // EXCLUIR USUÁRIO

  Future<void> excluirUsuario(
    Map<String, dynamic> usuario,
  ) async {
    final idUsuario = usuario['id'];

    if (idUsuario == null) return;

    final idAtual = usuarioAtual?['id'];

    if (idAtual.toString() == idUsuario.toString()) {
      mensagem('Você não pode excluir sua própria conta.');
      return;
    }

    final confirmar = await confirmarAcao(
      'Excluir usuário',
      'Deseja excluir ${usuario['nome']}? A exclusão pode ser impedida se houver empréstimos ou feedbacks vinculados.',
    );

    if (!confirmar) return;

    try {
      await requisicao(
        '/usuarios/excluir/$idUsuario',
        metodo: 'DELETE',
      );

      mensagem('Usuário excluído com sucesso!');

      await recarregarDados();
    } catch (e) {
      mensagem(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> recarregarDados() async {
    final resultados = await Future.wait([
      requisicao('/emprestimos/listar'),
      requisicao('/usuarios/listar'),
    ]);

    if (!mounted) return;

    setState(() {
      emprestimos = converterLista(resultados[0]);
      usuarios = converterLista(resultados[1]);
    });
  }

  // FILTROS

  List<Map<String, dynamic>> get emprestimosFiltrados {
    final termo = buscaEmprestimo.toLowerCase().trim();

    return emprestimos.where((e) {
      final texto = '${nomeLivro(e)} '
              '${nomeUsuario(e)} '
              '${rmUsuario(e)}'
          .toLowerCase();

      return texto.contains(termo);
    }).toList();
  }

  List<Map<String, dynamic>> get usuariosFiltrados {
    final termo = buscaUsuario.toLowerCase().trim();

    return usuarios.where((u) {
      final texto = '${u['nome']} '
              '${u['email']} '
              '${u['rm']}'
          .toLowerCase();

      return texto.contains(termo);
    }).toList();
  }

  // INTERFACE

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final texto = tema.colorScheme.onSurface;
    final fundo = tema.scaffoldBackgroundColor;
    final cartao = tema.cardColor;
    final cinza = tema.brightness == Brightness.dark
        ? Colors.white70
        : Colors.black54;

    if (!ehAdministrador || token == null && !carregando) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Administração'),
          backgroundColor: vermelho,
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Text(
            'Acesso exclusivo para administradores.',
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: fundo,
      appBar: AppBar(
        backgroundColor: vermelho,
        foregroundColor: Colors.white,
        title: const Text(
          'Administração',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar',
            onPressed: atualizando ? null : carregarAdmin,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: carregando
          ? const Center(
              child: CircularProgressIndicator(
                color: vermelho,
              ),
            )
          : RefreshIndicator(
              color: vermelho,
              onRefresh: carregarAdmin,
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  Text(
                    'PAINEL RESTRITO',
                    style: TextStyle(
                      color: vermelho,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Gerenciamento da biblioteca',
                    style: TextStyle(
                      color: texto,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Controle de empréstimos, prazos e usuários.',
                    style: TextStyle(color: cinza),
                  ),

                  const SizedBox(height: 22),

                  // RESUMO

                  Text(
                    'Resumo',
                    style: TextStyle(
                      color: texto,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 12),

                  LayoutBuilder(
                    builder: (context, constraints) {
                      final largura = constraints.maxWidth;

                      final colunas = largura > 600 ? 3 : 2;

                      return GridView.count(
                        crossAxisCount: colunas,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        childAspectRatio: largura > 600 ? 2.1 : 1.45,
                        children: [
                          _resumoCard(
                            'Empréstimos ativos',
                            totalAtivos.toString(),
                            Icons.menu_book,
                            cartao,
                            texto,
                            cinza,
                          ),
                          _resumoCard(
                            'Em atraso',
                            totalAtrasados.toString(),
                            Icons.warning_amber_rounded,
                            cartao,
                            texto,
                            cinza,
                          ),
                          _resumoCard(
                            'Usuários cadastrados',
                            usuarios.length.toString(),
                            Icons.people_alt_outlined,
                            cartao,
                            texto,
                            cinza,
                          ),
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 28),

                  // EMPRÉSTIMOS

                  _tituloSecao(
                    'Empréstimos',
                    Icons.menu_book_rounded,
                    texto,
                  ),

                  const SizedBox(height: 12),

                  TextField(
                    onChanged: (valor) {
                      setState(() {
                        buscaEmprestimo = valor;
                      });
                    },
                    decoration: InputDecoration(
                      hintText: 'Buscar por livro, aluno ou RM...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: cartao,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (emprestimosFiltrados.isEmpty)
                    _vazio(
                      'Nenhum empréstimo encontrado.',
                      cartao,
                      texto,
                    ),

                  ...emprestimosFiltrados.map(
                    (e) => _cardEmprestimo(
                      e,
                      cartao,
                      texto,
                      cinza,
                    ),
                  ),

                  const SizedBox(height: 28),

                  // USUÁRIOS

                  _tituloSecao(
                    'Usuários',
                    Icons.people_alt_outlined,
                    texto,
                  ),

                  const SizedBox(height: 12),

                  TextField(
                    onChanged: (valor) {
                      setState(() {
                        buscaUsuario = valor;
                      });
                    },
                    decoration: InputDecoration(
                      hintText: 'Buscar por nome, e-mail ou RM...',
                      prefixIcon: const Icon(Icons.search),
                      filled: true,
                      fillColor: cartao,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (usuariosFiltrados.isEmpty)
                    _vazio(
                      'Nenhum usuário encontrado.',
                      cartao,
                      texto,
                    ),

                  ...usuariosFiltrados.map(
                    (u) => _cardUsuario(
                      u,
                      cartao,
                      texto,
                      cinza,
                    ),
                  ),

                  const SizedBox(height: 25),
                ],
              ),
            ),
    );
  }

  Widget _resumoCard(
    String titulo,
    String valor,
    IconData icone,
    Color cartao,
    Color texto,
    Color cinza,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cartao,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icone, color: vermelho, size: 25),
          Text(
            valor,
            style: TextStyle(
              color: texto,
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            titulo,
            style: TextStyle(
              color: cinza,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tituloSecao(
    String titulo,
    IconData icone,
    Color texto,
  ) {
    return Row(
      children: [
        Icon(icone, color: vermelho),
        const SizedBox(width: 9),
        Text(
          titulo,
          style: TextStyle(
            color: texto,
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _vazio(
    String mensagemVazia,
    Color cartao,
    Color texto,
  ) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: cartao,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Text(
          mensagemVazia,
          style: TextStyle(color: texto),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _cardEmprestimo(
    Map<String, dynamic> e,
    Color cartao,
    Color texto,
    Color cinza,
  ) {
    final devolvido = e['devolvido'] == true;
    final atrasado = estaAtrasado(e);

    final situacao = devolvido
        ? 'Devolvido'
        : atrasado
            ? 'Em atraso'
            : 'Em posse';

    final corSituacao = devolvido
        ? Colors.green
        : atrasado
            ? Colors.red
            : Colors.orange;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: cartao,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            nomeLivro(e),
            style: TextStyle(
              color: texto,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          Row(
            children: [
              const Icon(
                Icons.person_outline,
                size: 17,
                color: vermelho,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  nomeUsuario(e),
                  style: TextStyle(color: texto),
                ),
              ),
            ],
          ),

          const SizedBox(height: 4),

          Text(
            'RM: ${rmUsuario(e)}',
            style: TextStyle(color: cinza, fontSize: 13),
          ),

          const SizedBox(height: 12),

          _linhaData(
            'Retirada',
            dataBR(e['data_emprestimo']),
            texto,
            cinza,
          ),

          const SizedBox(height: 5),

          _linhaData(
            'Devolução prevista',
            dataBR(e['data_devolucao']),
            texto,
            cinza,
          ),

          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: corSituacao.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              situacao,
              style: TextStyle(
                color: corSituacao,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),

          const SizedBox(height: 12),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (devolvido)
                OutlinedButton.icon(
                  onPressed: () => acaoEmprestimo(e, 'reabrir'),
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text('Reabrir'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: vermelho,
                  ),
                ),

              if (!devolvido) ...[
                OutlinedButton.icon(
                  onPressed: () => acaoEmprestimo(e, 'prazo'),
                  icon: const Icon(Icons.calendar_month, size: 17),
                  label: const Text('Alterar prazo'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: vermelho,
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => acaoEmprestimo(e, 'devolver'),
                  icon: const Icon(Icons.check, size: 17),
                  label: const Text('Registrar devolução'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: vermelho,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _linhaData(
    String titulo,
    String valor,
    Color texto,
    Color cinza,
  ) {
    return Row(
      children: [
        Text(
          '$titulo: ',
          style: TextStyle(
            color: cinza,
            fontSize: 13,
          ),
        ),
        Text(
          valor,
          style: TextStyle(
            color: texto,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _cardUsuario(
    Map<String, dynamic> u,
    Color cartao,
    Color texto,
    Color cinza,
  ) {
    final nome = u['nome']?.toString() ?? 'Sem nome';
    final email = u['email']?.toString() ?? '—';
    final rm = u['rm']?.toString() ?? '—';
    final funcao = u['funcao']?.toString() ?? 'ALUNO';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: cartao,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            nome,
            style: TextStyle(
              color: texto,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),

          const SizedBox(height: 7),

          Text(
            email,
            style: TextStyle(color: cinza, fontSize: 13),
          ),

          const SizedBox(height: 5),

          Text(
            'RM: $rm',
            style: TextStyle(color: cinza, fontSize: 13),
          ),

          const SizedBox(height: 9),

          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 17,
                color: vermelho,
              ),
              const SizedBox(width: 6),
              Text(
                funcao == 'ADM' ? 'Administrador' : 'Aluno',
                style: TextStyle(
                  color: texto,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => alterarPerfil(u),
                icon: const Icon(Icons.edit, size: 17),
                label: const Text('Alterar perfil'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: vermelho,
                ),
              ),

              OutlinedButton.icon(
                onPressed: () => excluirUsuario(u),
                icon: const Icon(Icons.delete_outline, size: 17),
                label: const Text('Excluir'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
