// ==========================================
// 7. GESTÃO DE USUÁRIOS (COM SUPORTE A EDIÇÃO)
// ==========================================

let usuarioEditandoId = null;

async function carregarUsuarios() {
    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        try {
            const { data, error } = await supabaseClient.from('usuarios_sistema').select('*').order('id', { ascending: true });
            if (!error && data) listaUsuarios = data;
        } catch (err) { 
            console.warn("Erro ao buscar usuários", err); 
        }
    }
    renderizarTabelaUsuarios();
}

function renderizarTabelaUsuarios() {
    const tbody = document.getElementById('tbUsuarios');
    if (!tbody) return;
    tbody.innerHTML = '';
    const host = document.getElementById('usrBuscaHost');
    if (host && !host._busca && window.BuscaUsuarios) host._busca = window.BuscaUsuarios.campos(host, () => renderizarTabelaUsuarios());

    if (!Array.isArray(listaUsuarios) || listaUsuarios.length === 0) {
        tbody.innerHTML = `<tr><td colspan="5" style="text-align:center;">Nenhum usuário cadastrado.</td></tr>`;
        return;
    }

    const visiveis = host && host._busca ? window.BuscaUsuarios.filtrar(listaUsuarios, host._busca.estado()) : listaUsuarios;
    if (host && host._busca) host._busca.info(`<b>${visiveis.length.toLocaleString('pt-BR')}</b> de ${listaUsuarios.length.toLocaleString('pt-BR')} usuário(s)`);
    if (!visiveis.length) { tbody.innerHTML = '<tr><td colspan="5" style="text-align:center;">Nenhum usuário encontrado.</td></tr>'; return; }
    visiveis.forEach(u => {
        const cargoLower = (u.cargo || 'usuario').toLowerCase();
        const tr = document.createElement('tr');
        tr.innerHTML = `
            <td><strong>${escaparHTML(u.nome || '-')}</strong></td>
            <td>${escaparHTML(u.usuario || '-')}</td>
            <td>${escaparHTML(u.email || '-')}</td>
            <td><span class="role-badge role-${escaparHTML(cargoLower)}">${escaparHTML(cargoLower.toUpperCase())}</span></td>
            <td>
                <button class="btn btn-primary" style="padding:2px 6px; font-size:0.75rem; margin-right:4px;" onclick="editarUsuario(${u.id})"><i class="fa-solid fa-pen-to-square"></i> Editar</button>
                <button class="btn btn-danger" style="padding:2px 6px; font-size:0.75rem;" onclick="excluirUsuario(${u.id})"><i class="fa-solid fa-user-minus"></i> Excluir</button>
            </td>
        `;
        tbody.appendChild(tr);
    });
}

function editarUsuario(id) {
    const usuario = listaUsuarios.find(u => Number(u.id) === Number(id));
    if (!usuario) {
        alert('Usuário não encontrado.');
        return;
    }

    usuarioEditandoId = usuario.id;

    const inputNome = document.getElementById('usrNome');
    const inputUsuario = document.getElementById('usrUsuario');
    const inputEmail = document.getElementById('usrEmail');
    const inputSenha = document.getElementById('usrSenha');
    const selectCargo = document.getElementById('usrCargo');
    
    if (inputNome) inputNome.value = usuario.nome || '';
    if (inputUsuario) inputUsuario.value = usuario.usuario || '';
    if (inputEmail) inputEmail.value = usuario.email || '';
    if (inputSenha) { inputSenha.value = ''; inputSenha.required = false; inputSenha.placeholder = 'Em branco = manter a atual'; }
    if (selectCargo) selectCargo.value = usuario.cargo || 'usuario';

    // Atualizar título do card e texto do botão
    const cardTitle = document.getElementById('tituloFormUsuario');
    if (cardTitle) cardTitle.innerHTML = `<i class="fa-solid fa-user-pen"></i> Editar Usuário / Equipe (ID: ${usuario.id})`;

    const btnSubmit = document.getElementById('btnSubmitUsuario');
    if (btnSubmit) btnSubmit.innerHTML = `<i class="fa-solid fa-check"></i> Salvar Alterações`;

    // Exibir botão de cancelar edição se existir
    const btnCancelar = document.getElementById('btnCancelarEdicaoUsuario');
    if (btnCancelar) btnCancelar.style.display = 'inline-block';

    // Rolar até o formulário
    const formCard = document.getElementById('formUsuario');
    if (formCard) formCard.scrollIntoView({ behavior: 'smooth' });
}

function cancelarEdicaoUsuario() {
    usuarioEditandoId = null;
    const form = document.getElementById('formUsuario');
    if (form) form.reset();
    const campoSenha = document.getElementById('usrSenha');
    if (campoSenha) { campoSenha.required = true; campoSenha.placeholder = '******'; }

    const cardTitle = document.getElementById('tituloFormUsuario');
    if (cardTitle) cardTitle.innerHTML = `<i class="fa-solid fa-user-plus"></i> Cadastrar Novo Usuário / Equipe`;

    const btnSubmit = document.getElementById('btnSubmitUsuario');
    if (btnSubmit) btnSubmit.innerHTML = `<i class="fa-solid fa-check"></i> Cadastrar Usuário`;

    const btnCancelar = document.getElementById('btnCancelarEdicaoUsuario');
    if (btnCancelar) btnCancelar.style.display = 'none';
}

async function cadastrarUsuario(e) {
    if (e) e.preventDefault();

    const dadosUsuario = {
        nome: document.getElementById('usrNome')?.value.trim() || '',
        usuario: document.getElementById('usrUsuario')?.value.trim() || '',
        email: document.getElementById('usrEmail')?.value.trim() || '',
        senha: document.getElementById('usrSenha')?.value.trim() || '',
        cargo: document.getElementById('usrCargo')?.value || 'usuario'
    };

    if (usuarioEditandoId && !dadosUsuario.senha) delete dadosUsuario.senha;

    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        if (usuarioEditandoId) {
            // Modo de Edição (UPDATE)
            const { error } = await supabaseClient
                .from('usuarios_sistema')
                .update(dadosUsuario)
                .eq('id', usuarioEditandoId);

            if (error) {
                alert('Erro ao atualizar usuário no Supabase: ' + error.message);
                return;
            }
            alert('Usuário atualizado com sucesso!');
        } else {
            // Modo de Cadastro (INSERT)
            const { error } = await supabaseClient
                .from('usuarios_sistema')
                .insert([dadosUsuario]);

            if (error) {
                alert('Erro ao cadastrar usuário no Supabase: ' + error.message);
                return;
            }
            alert('Usuário cadastrado com sucesso!');
        }
    } else {
        alert('Modo de demonstração local executado.');
    }

    cancelarEdicaoUsuario();
    carregarUsuarios();
}

async function excluirUsuario(id) {
    if (Number(id) === Number(usuarioAtual.id)) { alert('Você não pode excluir a própria conta.'); return; }
    if (confirm('Deseja realmente excluir este usuário do sistema?')) {
        if (typeof supabaseClient !== 'undefined' && supabaseClient) {
            await supabaseClient.from('usuarios_sistema').delete().eq('id', id);
        }
        alert('Usuário removido.');
        if (usuarioEditandoId === id) {
            cancelarEdicaoUsuario();
        }
        carregarUsuarios();
    }
}

// ==========================================
// 8. CIRCULAÇÃO E EMPRÉSTIMOS
// ==========================================
async function carregarEmprestimos() {
    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        try {
            const { data, error } = await supabaseClient.from('emprestimos').select('*').eq('status', 'Ativo');
            if (!error && data) listaEmprestimos = data;
        } catch (err) {
            console.warn("Erro ao buscar empréstimos", err);
        }
    }
    renderizarEmprestimos();
}

function populaSelectsEmprestimo() {
    const selLivro = document.getElementById('selectLivroEmprestimo');
    const selUsuario = document.getElementById('selectUsuarioEmprestimo');

    if (selLivro && Array.isArray(acervoCompleto)) {
        selLivro.innerHTML = '<option value="">Selecione um exemplar...</option>';
        acervoCompleto.filter(l => !l.em_desbaste).forEach(l => {
            selLivro.innerHTML += `<option value="${l.id}">${escaparHTML(l.titulo_principal || l.tituloPrincipal)}</option>`;
        });
    }

    if (selUsuario && Array.isArray(listaUsuarios)) {
        selUsuario.innerHTML = '<option value="">Selecione o usuário...</option>';
        listaUsuarios.forEach(u => {
            selUsuario.innerHTML += `<option value="${u.id}">${escaparHTML(u.nome)} (${escaparHTML(u.email)})</option>`;
        });
    }
}

async function registrarEmprestimo(e) {
    if (e) e.preventDefault();

    const livroId = document.getElementById('selectLivroEmprestimo')?.value;
    const usuarioId = document.getElementById('selectUsuarioEmprestimo')?.value;
    const dataDevolucao = document.getElementById('dataDevolucaoPrevista')?.value;

    if (!livroId || !usuarioId) {
        alert('Por favor, selecione um livro e um usuário.');
        return;
    }
    const obra = acervoCompleto.find(l => Number(l.id) === Number(livroId));
    const emUso = listaEmprestimos.filter(e => Number(e.livro_id) === Number(livroId)).length;
    if (emUso >= (Number(obra?.exemplares) || 1)) { alert('Todos os exemplares desta obra já estão emprestados.'); return; }
    if (dataDevolucao && new Date(dataDevolucao + 'T23:59:59') < new Date()) { alert('A data de devolução não pode estar no passado.'); return; }

    const novoEmp = {
        livro_id: Number(livroId),
        usuario_id: Number(usuarioId),
        data_emprestimo: new Date().toISOString(),
        data_devolucao_prevista: dataDevolucao || null,
        status: 'Ativo'
    };

    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        const { error } = await supabaseClient.from('emprestimos').insert([novoEmp]);
        if (error) {
            alert('Erro ao registrar empréstimo: ' + error.message);
            return;
        }
    }

    alert('Empréstimo registrado com sucesso!');
    const form = document.getElementById('formEmprestimo');
    if (form) form.reset();
    carregarEmprestimos();
}

function renderizarEmprestimos() {
    const tbody = document.getElementById('tabelaEmprestimosBody');
    if (!tbody) return;
    tbody.innerHTML = '';

    if (!Array.isArray(listaEmprestimos) || listaEmprestimos.length === 0) {
        tbody.innerHTML = '<tr><td colspan="4" style="text-align:center;">Nenhum empréstimo registrado.</td></tr>';
        return;
    }

    listaEmprestimos.forEach(emp => {
        const livro = Array.isArray(acervoCompleto) ? acervoCompleto.find(l => Number(l.id) === Number(emp.livro_id)) : null;
        const usr = Array.isArray(listaUsuarios) ? listaUsuarios.find(u => Number(u.id) === Number(emp.usuario_id)) : null;
        const dataFmt = emp.data_devolucao_prevista ? new Date(emp.data_devolucao_prevista).toLocaleDateString('pt-BR') : '-';

        const tr = document.createElement('tr');
        tr.innerHTML = `
            <td><strong>${escaparHTML(livro ? (livro.titulo_principal || livro.tituloPrincipal) : 'Obra Desconhecida')}</strong></td>
            <td>${escaparHTML(usr ? usr.nome : 'Usuário')}</td>
            <td>${escaparHTML(dataFmt)}</td>
            <td>
                <button class="btn btn-primary" style="padding:2px 6px; font-size:0.75rem;" onclick="devolverEmprestimo(${emp.id})"><i class="fa-solid fa-rotate-left"></i> Devolver</button>
            </td>
        `;
        tbody.appendChild(tr);
    });
}

async function devolverEmprestimo(id) {
    if (confirm('Confirmar devolução do livro?')) {
        if (typeof supabaseClient !== 'undefined' && supabaseClient) {
            await supabaseClient.from('emprestimos').update({ status: 'Devolvido' }).eq('id', id);
        }
        alert('Devolução concluída!');
        carregarEmprestimos();
    }
}

// ==========================================
// 9. RESERVAS, FAVORITOS E RESENHAS
// ==========================================
async function carregarReservas() {
    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        try {
            const { data, error } = await supabaseClient.from('reservas').select('*').order('id', { ascending: false });
            if (!error && data) listaReservas = data;
        } catch (err) {
            console.warn("Erro ao carregar reservas", err);
        }
    }
    renderizarGestaoReservas();
}

async function solicitarReserva(livroId) {
    if (typeof usuarioAtual === 'undefined' || !usuarioAtual || usuarioAtual.nome === 'Visitante (Público)' || !usuarioAtual.id) {
        alert('É necessário fazer login para reservar um livro.');
        if (typeof abrirModalLogin === 'function') abrirModalLogin();
        return;
    }

    const numLivroId = Number(livroId);
    const numUsuarioId = Number(usuarioAtual.id);

    if (!Array.isArray(listaReservas)) listaReservas = [];

    const jaReservado = listaReservas.some(r => Number(r.livro_id) === numLivroId && Number(r.usuario_id) === numUsuarioId && r.status === 'Pendente');
    if (jaReservado) {
        alert('Você já possui uma solicitação de reserva pendente para este livro.');
        return;
    }

    const novaReserva = {
        livro_id: numLivroId,
        usuario_id: numUsuarioId,
        data_reserva: new Date().toISOString(),
        status: 'Pendente'
    };

    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        try {
            const { data, error } = await supabaseClient.from('reservas').insert([novaReserva]).select();
            if (error) throw error;
            if (data && data.length > 0) novaReserva.id = data[0].id;
        } catch (err) {
            console.error("Erro ao salvar reserva no Supabase", err);
            alert("Erro ao realizar reserva: " + (err.message || 'Falha na conexão.'));
            return;
        }
    }

    if (!novaReserva.id) novaReserva.id = Date.now();
    listaReservas.push(novaReserva);

    alert('Livro reservado com sucesso!');
    await carregarReservas();

    const tabPerfil = document.getElementById('tab-perfil');
    if (tabPerfil && tabPerfil.classList.contains('active') && typeof carregarPerfilUsuario === 'function') {
        carregarPerfilUsuario();
    }
}

function renderizarGestaoReservas() {
    const tbody = document.getElementById('tbGestaoReservasBody');
    if (!tbody) return;
    tbody.innerHTML = '';

    if (!Array.isArray(listaReservas)) listaReservas = [];

    const pendentes = listaReservas.filter(r => r.status === 'Pendente');
    if (pendentes.length === 0) {
        tbody.innerHTML = `<tr><td colspan="5" style="text-align:center;">Nenhuma reserva pendente.</td></tr>`;
        return;
    }

    pendentes.forEach(res => {
        const livro = Array.isArray(acervoCompleto) ? acervoCompleto.find(l => Number(l.id) === Number(res.livro_id)) : null;
        const usr = Array.isArray(listaUsuarios) ? listaUsuarios.find(u => Number(u.id) === Number(res.usuario_id)) : null;
        const nomeUsuario = usr ? usr.nome : 'Leitor';
        const dataFormatada = res.data_reserva ? new Date(res.data_reserva).toLocaleDateString('pt-BR') : '-';

        const tr = document.createElement('tr');
        tr.innerHTML = `
            <td><strong>${escaparHTML(livro ? (livro.titulo_principal || livro.tituloPrincipal) : 'Obra Removida')}</strong></td>
            <td>${escaparHTML(nomeUsuario)}</td>
            <td>${escaparHTML(dataFormatada)}</td>
            <td><span class="role-badge role-usuario">${escaparHTML(res.status)}</span></td>
            <td>
                <button class="btn btn-primary" style="padding:2px 6px; font-size:0.75rem;" onclick="atenderReserva(${res.id})"><i class="fa-solid fa-check"></i> Atender</button>
                <button class="btn btn-danger" style="padding:2px 6px; font-size:0.75rem; margin-left:4px;" onclick="cancelarReserva(${res.id})"><i class="fa-solid fa-xmark"></i> Cancelar</button>
            </td>
        `;
        tbody.appendChild(tr);
    });
}

async function atenderReserva(reservaId) {
    if (confirm('Marcar esta reserva como concluída?')) {
        if (typeof supabaseClient !== 'undefined' && supabaseClient) {
            try { await supabaseClient.from('reservas').update({ status: 'Concluida' }).eq('id', reservaId); } catch (e) {}
        }
        await carregarReservas();
    }
}

async function cancelarReserva(reservaId) {
    if (confirm('Deseja cancelar esta reserva?')) {
        if (typeof supabaseClient !== 'undefined' && supabaseClient) {
            try { await supabaseClient.from('reservas').update({ status: 'Cancelada' }).eq('id', reservaId); } catch (e) {}
        }
        await carregarReservas();
        const tabPerfil = document.getElementById('tab-perfil');
        if (tabPerfil && tabPerfil.classList.contains('active') && typeof carregarPerfilUsuario === 'function') {
            carregarPerfilUsuario();
        }
    }
}

async function carregarFavoritos() {
    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        try {
            const { data, error } = await supabaseClient.from('favoritos').select('*');
            if (!error && data) listaFavoritos = data;
        } catch (err) {
            console.warn("Erro ao carregar favoritos", err);
        }
    }
}

async function alternarFavorito(livroId) {
    if (typeof usuarioAtual === 'undefined' || !usuarioAtual || usuarioAtual.nome === 'Visitante (Público)' || !usuarioAtual.id) {
        alert('Faça login para favoritar livros.');
        if (typeof abrirModalLogin === 'function') abrirModalLogin();
        return;
    }

    const numLivroId = Number(livroId);
    const numUsuarioId = Number(usuarioAtual.id);

    if (!Array.isArray(listaFavoritos)) listaFavoritos = [];

    const index = listaFavoritos.findIndex(f => Number(f.livro_id) === numLivroId && Number(f.usuario_id) === numUsuarioId);

    if (index >= 0) {
        if (typeof supabaseClient !== 'undefined' && supabaseClient) {
            await supabaseClient.from('favoritos').delete().eq('usuario_id', numUsuarioId).eq('livro_id', numLivroId);
        }
        listaFavoritos.splice(index, 1);
        alert('Livro removido dos favoritos.');
    } else {
        const favorito = { usuario_id: numUsuarioId, livro_id: numLivroId };
        if (typeof supabaseClient !== 'undefined' && supabaseClient) {
            const { error } = await supabaseClient.from('favoritos').insert([favorito]);
            if (error) {
                alert('Erro ao salvar favorito: ' + error.message);
                return;
            }
        }
        listaFavoritos.push(favorito);
        alert('Livro adicionado aos favoritos!');
    }

    filtrarAcervoAgora();
    const tabPerfil = document.getElementById('tab-perfil');
    if (tabPerfil && tabPerfil.classList.contains('active') && typeof carregarPerfilUsuario === 'function') {
        carregarPerfilUsuario();
    }
}

async function carregarResenhas() {
    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        try {
            const { data, error } = await supabaseClient.from('resenhas').select('*').order('id', { ascending: false });
            if (!error && data) listaResenhas = data;
        } catch (e) {
            console.warn("Erro ao carregar resenhas", e);
        }
    }
}

async function publicarResenha() {
    if (typeof usuarioAtual === 'undefined' || !usuarioAtual || usuarioAtual.nome === 'Visitante (Público)' || !usuarioAtual.id) {
        alert('Faça login para escrever resenhas.');
        if (typeof abrirModalLogin === 'function') abrirModalLogin();
        return;
    }

    if (typeof livroCIPSelecionado === 'undefined' || !livroCIPSelecionado) return;

    const notaElem = document.getElementById('resenhaNota');
    const textoElem = document.getElementById('resenhaTexto');

    const nota = notaElem ? parseInt(notaElem.value, 10) || 5 : 5;
    const texto = textoElem ? textoElem.value.trim() : '';

    if (!texto) {
        alert('Por favor, escreva um comentário antes de publicar.');
        return;
    }

    const novaResenha = {
        livro_id: Number(livroCIPSelecionado.id),
        usuario_id: Number(usuarioAtual.id),
        nome_usuario: usuarioAtual.nome,
        nota: nota,
        comentario: texto,
        data_resenha: new Date().toISOString(),
        status: 'pendente'
    };

    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        const { data, error } = await supabaseClient.from('resenhas').insert([novaResenha]).select();
        if (error) {
            alert("Erro ao salvar resenha: " + error.message);
            return;
        }
        if (data && data.length > 0) novaResenha.id = data[0].id;
    }

    if (!novaResenha.id) novaResenha.id = Date.now();
    if (!Array.isArray(listaResenhas)) listaResenhas = [];
    listaResenhas.unshift(novaResenha);

    if (textoElem) textoElem.value = '';
    alert('Sua resenha foi enviada com sucesso e aguarda aprovação!');
    exibirResenhasModal(livroCIPSelecionado.id);
}

function exibirResenhasModal(livroId) {
    const container = document.getElementById('containerResenhasLivro');
    if (!container) return;
    container.innerHTML = '';

    const isEquipe = typeof usuarioAtual !== 'undefined' && usuarioAtual && (usuarioAtual.cargo === 'bibliotecario' || usuarioAtual.cargo === 'estagiario');

    if (!Array.isArray(listaResenhas)) listaResenhas = [];

    const resenhasLivro = listaResenhas.filter(r => {
        if (Number(r.livro_id) !== Number(livroId)) return false;
        const status = r.status || 'aprovada';
        return status === 'aprovada' || isEquipe || (usuarioAtual && Number(r.usuario_id) === Number(usuarioAtual.id));
    });

    if (resenhasLivro.length === 0) {
        container.innerHTML = '<p style="color:var(--text-muted); font-size:0.85rem;">Seja o primeiro leitor a publicar uma resenha para esta obra!</p>';
        return;
    }

    resenhasLivro.forEach(r => {
        const estrelas = '⭐'.repeat(r.nota || 5);
        const dataFmt = new Date(r.data_resenha || Date.now()).toLocaleDateString('pt-BR');
        const status = r.status || 'aprovada';

        let badgeStatus = '';
        if (status === 'pendente') {
            badgeStatus = '<span class="role-badge role-estagiario" style="margin-left:6px;">Em Análise</span>';
        } else if (status === 'rejeitada') {
            badgeStatus = '<span class="role-badge" style="background:rgba(248,113,113,0.2); color:var(--accent-red); margin-left:6px;">Rejeitada</span>';
        }

        let acoesEquipe = '';
        if (isEquipe && status === 'pendente') {
            acoesEquipe = `
                <div style="margin-top:8px; display:flex; gap:6px;">
                    <button class="btn btn-primary" style="padding:2px 8px; font-size:0.75rem;" onclick="aprovarResenha(${r.id})"><i class="fa-solid fa-check"></i> Aprovar</button>
                    <button class="btn btn-danger" style="padding:2px 8px; font-size:0.75rem;" onclick="rejeitarResenha(${r.id})"><i class="fa-solid fa-xmark"></i> Rejeitar</button>
                </div>
            `;
        }

        container.innerHTML += `
            <div style="background: var(--bg-card); border: 1px solid var(--border-color); padding: 8px 12px; border-radius: 6px; margin-bottom: 8px;">
                <div style="display:flex; justify-content:space-between; align-items:center; font-size:0.8rem; margin-bottom:4px;">
                    <div>
                        <strong>${escaparHTML(r.nome_usuario || 'Leitor Anônimo')}</strong>
                        ${badgeStatus}
                    </div>
                    <span style="color:var(--text-muted);">${escaparHTML(dataFmt)}</span>
                </div>
                <div style="font-size:0.8rem; color:#f59e0b; margin-bottom:4px;">${escaparHTML(estrelas)}</div>
                <div style="font-size:0.85rem;">"${escaparHTML(r.comentario || '')}"</div>
                ${acoesEquipe}
            </div>
        `;
    });
}

async function aprovarResenha(id) {
    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        try { await supabaseClient.from('resenhas').update({ status: 'aprovada' }).eq('id', id); } catch (e) {}
    }
    await carregarResenhas();
    alert('Resenha aprovada com sucesso!');
}

async function rejeitarResenha(id) {
    if (typeof supabaseClient !== 'undefined' && supabaseClient) {
        try { await supabaseClient.from('resenhas').update({ status: 'rejeitada' }).eq('id', id); } catch (e) {}
    }
    await carregarResenhas();
    alert('Resenha rejeitada.');
}

function abrirModalPreCadastro() {
    document.getElementById('modalLogin')?.classList.remove('active');
    document.getElementById('modalPreCadastro')?.classList.add('active');
}

function fecharModalPreCadastro() {
    document.getElementById('modalPreCadastro')?.classList.remove('active');
}

const PRE = id => document.getElementById(id);
function alternarSenhaPre() { const i = PRE('preSenha'); i.type = i.type === 'password' ? 'text' : 'password'; PRE('preSenha2').type = i.type; }
function validarPreCadastro(mostrar) {
    const v = id => PRE(id).value.trim(), erro = {}, f = PRE('preSenha').value, dica = {};
    if (v('preNome').split(/\s+/).filter(Boolean).length < 2) erro.preNome = 'Informe nome e sobrenome.';
    if (!/^[a-z0-9._-]{3,24}$/i.test(v('preUsuario'))) erro.preUsuario = '3–24 caracteres: letras, números, ponto, _ ou -.';
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(v('preEmail'))) erro.preEmail = 'E-mail inválido.';
    const t = PRE('preTelefone'), d = t.value.replace(/\D/g, '').slice(0, 11), c = d.length > 10 ? 7 : 6;
    t.value = d.length > 6 ? `(${d.slice(0, 2)}) ${d.slice(2, c)}-${d.slice(c)}` : d.length > 2 ? `(${d.slice(0, 2)}) ${d.slice(2)}` : d;
    if (d && d.length < 10) erro.preTelefone = 'Telefone incompleto.';
    const pts = [f.length >= 8, /[a-z]/.test(f) && /[A-Z]/.test(f), /\d/.test(f), /[^\w\s]/.test(f)].filter(Boolean).length;
    PRE('preForca').style.cssText = `width:${f ? pts * 25 : 0}%;background:${pts < 3 ? '#ef4444' : pts < 4 ? '#f59e0b' : '#10b981'}`;
    if (f.length < 8) erro.preSenha = 'Use pelo menos 8 caracteres.'; else if (pts < 3) dica.preSenha = 'Dica: misture maiúsculas, números ou símbolos para ficar mais forte.';
    if (PRE('preSenha2').value !== f) erro.preSenha2 = 'As senhas não coincidem.';
    document.querySelectorAll('.pre-msg').forEach(m => { const k = m.dataset.for; m.textContent = (mostrar || PRE(k).value) ? (erro[k] || dica[k] || '') : ''; });
    if (!PRE('preTermos').checked) erro.preTermos = 'Aceite as regras de convivência.';
    return erro;
}
async function realizarPreCadastro(event) {
    event.preventDefault(); const box = PRE('preErro'), mostrar = m => { box.textContent = m; box.classList.remove('hidden'); };
    box.classList.add('hidden'); const erro = validarPreCadastro(true), chaves = Object.keys(erro);
    if (chaves.length) { mostrar(chaves.length === 1 && erro.preTermos ? 'Marque a caixa de aceite das regras para continuar.' : 'Corrija os campos destacados para continuar.'); PRE(chaves[0])?.focus(); return; }
    if (typeof supabaseClient === 'undefined' || !supabaseClient) return mostrar('Sem conexão com o banco de dados. Verifique a internet e tente novamente.');
    const btn = PRE('btnPreCadastro'), v = id => PRE(id).value.trim(), nome = v('preNome'), usuario = v('preUsuario'), email = v('preEmail').toLowerCase(), tel = v('preTelefone');
    btn.disabled = true; btn.textContent = 'Criando conta…';
    try {
        for (const [col, val, msg, campo] of [['usuario', usuario, 'Nome de usuário indisponível.', 'preUsuario'], ['email', email, 'E-mail já cadastrado.', 'preEmail']]) {
            const { data } = await supabaseClient.from('usuarios_sistema').select('id').eq(col, val).limit(1);
            if (data?.length) { document.querySelector(`[data-for="${campo}"]`).textContent = msg; PRE(campo).focus(); return mostrar(msg); }
        }
        const base = { nome, usuario, email, senha: PRE('preSenha').value, cargo: 'usuario', presencial_validado: false };
        let { error } = await supabaseClient.from('usuarios_sistema').insert([tel ? { ...base, telefone: tel } : base]);
        if (error && tel && /telefone|column|schema/i.test(error.message || '')) ({ error } = await supabaseClient.from('usuarios_sistema').insert([base]));   // coluna telefone pode não existir
        if (error) throw error;
        alert('Conta criada com sucesso! Entre com seu usuário e senha. Para empréstimos físicos, valide o cadastro na biblioteca.');
        PRE('formPreCadastro').reset(); validarPreCadastro(false); fecharModalPreCadastro();
        if (typeof carregarUsuarios === 'function') carregarUsuarios();
        abrirModalLogin();
    } catch (error) {
        console.error('Erro no pré-registro:', error);
        mostrar(error.code === '23505' ? 'Usuário ou e-mail já cadastrado.' : (error.code === '42501' || /row-level security/i.test(error.message || '')) ? 'O banco recusou o cadastro (permissão/RLS). Peça ao administrador para permitir INSERT em usuarios_sistema.' : 'Não foi possível criar a conta: ' + (error.message || 'tente novamente.'));
    } finally { btn.disabled = false; btn.textContent = 'Criar conta'; }
}
