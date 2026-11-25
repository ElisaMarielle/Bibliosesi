const API = "https://bibliosesi.vercel.app";
const usuario = JSON.parse(localStorage.getItem("usuario"));
const token = localStorage.getItem("token");
const POR_PAGINA = 25;

let emprestimos = [];
let usuarios = [];
let paginaEmprestimos = 1;
let paginaUsuarios = 1;
let usuarioEditando = null;

// Só deixa ADM ficar na página
if (!usuario || usuario.funcao !== "ADM" || !token) {
    alert("Esta página é exclusiva para administradores.");
    window.location.href = "inicial.htm";
}

function dataBR(data) {
    return new Date(data).toLocaleDateString("pt-BR");
}

function escapar(texto) {
    return String(texto).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

async function requisicao(url, metodo, dados) {
    const opcoes = {
        method: metodo || "GET",
        headers: { "Authorization": "Bearer " + token }
    };

    if (dados) {
        opcoes.headers["Content-Type"] = "application/json";
        opcoes.body = JSON.stringify(dados);
    }

    const resposta = await fetch(url, opcoes);
    const resultado = await resposta.json().catch(() => ({}));

    if (!resposta.ok) {
        throw new Error(resultado.mensagem || "Erro " + resposta.status);
    }
    return resultado;
}

function estaAtrasado(emprestimo) {
    return !emprestimo.devolvido && new Date(emprestimo.data_devolucao) < new Date();
}

//=====================================================================//

async function carregarAdmin() {
    try {
        emprestimos = await requisicao(API + "/emprestimos/listar");
        usuarios = await requisicao(API + "/usuarios/listar");

        mostrarEmprestimos();
        mostrarUsuarios();
        atualizarResumo();
    } catch (erro) {
        alert(erro.message);
    }
}

function atualizarResumo() {
    let ativos = 0;
    let atrasados = 0;

    emprestimos.forEach(emprestimo => {
        if (!emprestimo.devolvido) ativos++;
        if (estaAtrasado(emprestimo)) atrasados++;
    });

    document.querySelector("#total-ativos").textContent = ativos;
    document.querySelector("#total-atrasados").textContent = atrasados;
    document.querySelector("#total-usuarios").textContent = usuarios.length;
}

//=====================================================================//
// Paginação: mostra as setinhas e o número da página

function mostrarPaginacao(idDiv, total, pagina, mudarPagina) {
    const div = document.querySelector(idDiv);
    const totalPaginas = Math.ceil(total / POR_PAGINA);

    div.innerHTML = "";
    if (totalPaginas <= 1) return;

    const voltar = document.createElement("button");
    voltar.innerHTML = '<i class="fa-solid fa-chevron-left"></i>';
    voltar.disabled = pagina === 1;
    voltar.addEventListener("click", () => mudarPagina(pagina - 1));

    const texto = document.createElement("span");
    texto.textContent = "Página " + pagina + " de " + totalPaginas;

    const avancar = document.createElement("button");
    avancar.innerHTML = '<i class="fa-solid fa-chevron-right"></i>';
    avancar.disabled = pagina === totalPaginas;
    avancar.addEventListener("click", () => mudarPagina(pagina + 1));

    div.appendChild(voltar);
    div.appendChild(texto);
    div.appendChild(avancar);
}

//=====================================================================//
// Empréstimos

function mostrarEmprestimos() {
    const tbody = document.querySelector("#tabela-emprestimos");
    const busca = document.querySelector("#busca-emprestimo").value.toLowerCase();

    const lista = emprestimos.filter(emprestimo => {
        const texto = emprestimo.livro.titulo + " " + emprestimo.usuario.nome + " " + emprestimo.usuario.rm;
        return texto.toLowerCase().includes(busca);
    });

    const totalPaginas = Math.ceil(lista.length / POR_PAGINA) || 1;
    if (paginaEmprestimos > totalPaginas) paginaEmprestimos = totalPaginas;

    tbody.innerHTML = "";

    if (lista.length === 0) {
        tbody.innerHTML = '<tr><td colspan="6" class="vazio">Nenhum empréstimo encontrado.</td></tr>';
        mostrarPaginacao("#paginacao-emprestimos", 0, 1, mostrarEmprestimos);
        return;
    }

    const inicio = (paginaEmprestimos - 1) * POR_PAGINA;
    const pagina = lista.slice(inicio, inicio + POR_PAGINA);

    pagina.forEach(emprestimo => {
        let status = '<span class="status-pill">Emprestado</span>';
        let botoes = '<button data-acao="prazo">Alterar prazo</button><button class="secundario" data-acao="entregar">Marcar como entregue</button>';

        if (emprestimo.devolvido) {
            status = '<span class="status-pill devolvido">Entregue</span>';
            botoes = '<button class="secundario" data-acao="emprestar">Marcar como emprestado</button>';
        } else if (estaAtrasado(emprestimo)) {
            status = '<span class="status-pill atrasado">Em atraso</span>';
        }

        const tr = document.createElement("tr");
        tr.innerHTML = `
            <td>${escapar(emprestimo.livro.titulo)}</td>
            <td>${escapar(emprestimo.usuario.nome)}<br><small>RM ${escapar(emprestimo.usuario.rm)}</small></td>
            <td>${dataBR(emprestimo.data_emprestimo)}</td>
            <td>${dataBR(emprestimo.data_devolucao)}</td>
            <td>${status}</td>
            <td class="acoes">${botoes}</td>`;

        tr.querySelectorAll("button").forEach(botao => {
            botao.addEventListener("click", () => acaoEmprestimo(emprestimo, botao.dataset.acao));
        });

        tbody.appendChild(tr);
    });

    mostrarPaginacao("#paginacao-emprestimos", lista.length, paginaEmprestimos, (novaPagina) => {
        paginaEmprestimos = novaPagina;
        mostrarEmprestimos();
    });
}

async function acaoEmprestimo(emprestimo, acao) {
    let dados = {};

    if (acao === "entregar") {
        if (!confirm('Marcar "' + emprestimo.livro.titulo + '" como entregue?')) return;
        dados = { devolvido: true };

    } else if (acao === "emprestar") {
        if (!confirm("Marcar como emprestado de novo? O prazo volta a ser de 14 dias a partir de hoje.")) return;
        const hoje = new Date();
        const prazo = new Date();
        prazo.setDate(prazo.getDate() + 14);
        dados = { devolvido: false, data_emprestimo: hoje.toISOString(), data_devolucao: prazo.toISOString() };

    } else {
        const valor = prompt("Nova data de devolução (DD/MM/AAAA):", dataBR(emprestimo.data_devolucao));
        if (!valor) return;

        const partes = valor.split("/");
        const novaData = new Date(partes[2], partes[1] - 1, partes[0]);
        if (partes.length !== 3 || isNaN(novaData.getTime())) {
            alert("Data inválida. Use DD/MM/AAAA.");
            return;
        }
        dados = { data_devolucao: novaData.toISOString() };
    }

    try {
        await requisicao(API + "/emprestimos/atualizar/" + emprestimo.id, "PUT", dados);
        carregarAdmin(); // recarrega a lista e os números lá de cima
    } catch (erro) {
        alert(erro.message);
    }
}

//=====================================================================//
// Usuários

function mostrarUsuarios() {
    const tbody = document.querySelector("#tabela-usuarios");
    const busca = document.querySelector("#busca-usuario").value.toLowerCase();

    const lista = usuarios.filter(u => {
        const texto = u.nome + " " + u.email + " " + u.rm;
        return texto.toLowerCase().includes(busca);
    });

    const totalPaginas = Math.ceil(lista.length / POR_PAGINA) || 1;
    if (paginaUsuarios > totalPaginas) paginaUsuarios = totalPaginas;

    tbody.innerHTML = "";

    if (lista.length === 0) {
        tbody.innerHTML = '<tr><td colspan="5" class="vazio">Nenhum usuário encontrado.</td></tr>';
        mostrarPaginacao("#paginacao-usuarios", 0, 1, mostrarUsuarios);
        return;
    }

    const inicio = (paginaUsuarios - 1) * POR_PAGINA;
    const pagina = lista.slice(inicio, inicio + POR_PAGINA);

    pagina.forEach(u => {
        const tr = document.createElement("tr");
        tr.innerHTML = `
            <td>${escapar(u.nome)}</td>
            <td>${escapar(u.email)}</td>
            <td>${escapar(u.rm)}</td>
            <td>${escapar(u.funcao)}</td>
            <td class="acoes">
                <button data-acao="editar">Editar</button>
                <button class="secundario" data-acao="excluir">Excluir</button>
            </td>`;

        tr.querySelector('[data-acao="editar"]').addEventListener("click", () => abrirEdicao(u));
        tr.querySelector('[data-acao="excluir"]').addEventListener("click", () => excluirUsuario(u));

        tbody.appendChild(tr);
    });

    mostrarPaginacao("#paginacao-usuarios", lista.length, paginaUsuarios, (novaPagina) => {
        paginaUsuarios = novaPagina;
        mostrarUsuarios();
    });
}

function abrirEdicao(u) {
    usuarioEditando = u;
    document.querySelector("#edit-nome").value = u.nome;
    document.querySelector("#edit-email").value = u.email;
    document.querySelector("#edit-rm").value = u.rm;
    document.querySelector("#edit-funcao").value = u.funcao;
    document.querySelector("#modal-usuario").hidden = false;
}

function fecharEdicao() {
    usuarioEditando = null;
    document.querySelector("#modal-usuario").hidden = true;
}

async function salvarEdicao() {
    const nome = document.querySelector("#edit-nome").value.trim();
    const email = document.querySelector("#edit-email").value.trim().toLowerCase();
    const rm = document.querySelector("#edit-rm").value.trim();
    const funcao = document.querySelector("#edit-funcao").value;

    if (nome === "") {
        alert("Informe o nome.");
        return;
    }
    if (!email.endsWith("@portalsesisp.org.br")) {
        alert("O e-mail deve ser institucional (@portalsesisp.org.br)");
        return;
    }
    if (!/^\d{4}$/.test(rm)) {
        alert("O RM deve conter exatamente 4 números.");
        return;
    }
    if (usuarioEditando.id === usuario.id && funcao !== "ADM") {
        alert("Você não pode remover o seu próprio acesso de administrador.");
        return;
    }

    try {
        await requisicao(API + "/usuarios/atualizar/" + usuarioEditando.id, "PUT", {
            nome: nome,
            email: email,
            rm: Number(rm),
            funcao: funcao
        });
        fecharEdicao();
        carregarAdmin();
    } catch (erro) {
        alert(erro.message);
    }
}

async function excluirUsuario(u) {
    if (u.id === usuario.id) {
        alert("Você não pode excluir a sua própria conta.");
        return;
    }
    if (!confirm("Excluir o usuário " + u.nome + "?")) return;

    try {
        await requisicao(API + "/usuarios/excluir/" + u.id, "DELETE");
        carregarAdmin();
    } catch (erro) {
        alert(erro.message);
    }
}

//=====================================================================//

document.querySelector("#busca-emprestimo").addEventListener("input", () => {
    paginaEmprestimos = 1;
    mostrarEmprestimos();
});
document.querySelector("#busca-usuario").addEventListener("input", () => {
    paginaUsuarios = 1;
    mostrarUsuarios();
});
document.querySelector("#atualizar").addEventListener("click", carregarAdmin);
document.querySelector("#edit-cancelar").addEventListener("click", fecharEdicao);
document.querySelector("#edit-salvar").addEventListener("click", salvarEdicao);

if (usuario && usuario.funcao === "ADM") carregarAdmin();
