import React, { useState } from 'react';
import { useNavigate, Link } from 'react-router-dom';
import { ArrowLeft, Check, Info, User, KeyRound, Loader2, AtSign } from 'lucide-react';
import { supabase } from '../backend/supabaseClient';
import {
  somenteLetras, mascaraTelefone, mascaraEmail, mascaraCPF, mascaraCNPJ,
  telefoneCompleto, emailValido, valorDigitado, TAMANHO,
} from '../utils/mascaras';
import { normalizarUsuario, usuarioValido, documentoGestorValido } from '../utils/gestor';
import MarcaHabitare from '../components/MarcaHabitare';
import './NovoCondominio.css';

const MASCARAS = {
  nome: somenteLetras,
  telefone: mascaraTelefone,
  email: mascaraEmail,
};

// Cadastro do Gestor de condomínios (síndico profissional). Não precisa de aprovação:
// a conta nasce sem condomínio; o Master de cada condomínio o nomeia pelo @.
const CadastroGestor = () => {
  const navigate = useNavigate();
  const [formData, setFormData] = useState({
    nome: '', usuario: '', telefone: '', tipoDocumento: 'CPF', documento: '', email: '', senha: '', confirmarSenha: '',
  });
  // Máscara do documento conforme o tipo escolhido (CPF da pessoa ou CNPJ da empresa)
  const mascaraDoc = (tipo) => (tipo === 'CNPJ' ? mascaraCNPJ : mascaraCPF);
  const [loading, setLoading] = useState(false);
  const [errorMsg, setErrorMsg] = useState(null);
  const [enviado, setEnviado] = useState(false);

  const handleInputChange = (e) => {
    const { id, value } = e.target;
    const mascara = MASCARAS[id];
    if (id === 'tipoDocumento') {
      // Refaz a máscara do que já foi digitado no novo formato
      return setFormData(prev => ({ ...prev, tipoDocumento: value, documento: mascaraDoc(value)(prev.documento) }));
    }
    const novo = id === 'usuario' ? normalizarUsuario(value)
      : id === 'documento' ? valorDigitado(e, mascaraDoc(formData.tipoDocumento))
      : mascara ? valorDigitado(e, mascara) : value;
    setFormData(prev => ({ ...prev, [id]: novo }));
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setErrorMsg(null);

    const problema =
      formData.nome.trim().length < 2         ? 'Informe seu nome.' :
      !usuarioValido(formData.usuario)        ? 'O @ precisa ter de 3 a 30 caracteres: letras, números, ponto ou sublinhado.' :
      !telefoneCompleto(formData.telefone)    ? 'O telefone precisa ter DDD + 9 números.' :
      !documentoGestorValido(formData.tipoDocumento, formData.documento)
        ? (formData.tipoDocumento === 'CPF' ? 'O CPF precisa ter 11 números.' : 'O CNPJ precisa ter 14 números.') :
      !emailValido(formData.email)            ? 'Informe um e-mail válido (ex.: nome@gmail.com).' :
      formData.senha.length < 6               ? 'A senha precisa ter pelo menos 6 caracteres.' :
      formData.senha !== formData.confirmarSenha ? 'As senhas não coincidem. Digite a mesma senha nos dois campos.' :
      null;
    if (problema) return setErrorMsg(problema);

    setLoading(true);
    try {
      // O banco cria o perfil profissional na mesma transação da conta
      const { error } = await supabase.auth.signUp({
        email: formData.email,
        password: formData.senha,
        options: {
          data: {
            tipo: 'sindico_profissional',
            nome: formData.nome.trim(),
            usuario: formData.usuario,
            telefone: formData.telefone,
            tipo_documento: formData.tipoDocumento,
            documento: formData.documento,
          },
        },
      });
      if (error) {
        if (/already registered/i.test(error.message)) throw new Error('Este e-mail já está cadastrado.');
        // O formato já foi conferido aqui; o erro do banco que sobra é @ ou CPF repetido
        if (/database error/i.test(error.message)) throw new Error('Esse @ ou esse CPF já está cadastrado. Confira os dados ou escolha outro @.');
        throw error;
      }
      await supabase.auth.signOut();
      setEnviado(true);
    } catch (erro) {
      console.error('Erro no cadastro do gestor:', erro);
      setErrorMsg(erro.message || 'Erro inesperado ao realizar cadastro.');
    } finally {
      setLoading(false);
    }
  };

  const campo = (rotulo, props, classe = '') => (
    <div className={`nc-form-group ${classe}`}>
      <label className="nc-label" htmlFor={props.id}>{rotulo}</label>
      <input className="nc-input" value={formData[props.id]} onChange={handleInputChange} disabled={loading} {...props} />
    </div>
  );

  return (
    <div className="nc-page">
      <div className="nc-topbar">
        <div className="nc-topbar-esquerda">
          <MarcaHabitare />
          <span className="nc-topbar-divisor" aria-hidden="true" />
          <h1 className="nc-title">Cadastro de gestor de condomínios</h1>
        </div>
        <button className="nc-btn-outline" onClick={() => navigate('/login')}>
          <ArrowLeft size={16} /> Voltar
        </button>
      </div>

      <div className="nc-content-container">
        <div className="nc-card">
          {enviado ? (
            <div className="nc-success-state">
              <div className="nc-success-icon"><Check size={40} /></div>
              <h2>Conta criada!</h2>
              <p>
                Entre com o e-mail e a senha informados. Para administrar um condomínio, passe o seu
                @ <strong>@{formData.usuario}</strong> ao Master do condomínio: ele nomeia você como síndico.
              </p>
              <div className="nc-success-actions">
                <button className="nc-btn-primary" onClick={() => navigate('/login')}>Ir para o login</button>
              </div>
            </div>
          ) : (
            <form onSubmit={handleSubmit} noValidate>
              <h2 className="nc-step-title">Sou gestor de condomínios</h2>
              <p className="nc-step-subtitle">
                Para síndicos profissionais, que administram um ou mais condomínios sem morar neles.
              </p>

              {errorMsg && <div className="nc-erro" role="alert">{errorMsg}</div>}

              <div className="nc-section-header">
                <User size={18} />
                <h3>Seus dados</h3>
              </div>
              <div className="nc-form-grid">
                {campo('Nome completo *', { id: 'nome', type: 'text', maxLength: TAMANHO.nome, autoComplete: 'name', onCompositionEnd: handleInputChange }, 'full-width')}
                <div className="nc-form-group">
                  <label className="nc-label" htmlFor="usuario">Seu @ *</label>
                  <div className="nc-input-arroba">
                    <AtSign size={16} aria-hidden="true" />
                    <input id="usuario" className="nc-input" value={formData.usuario} onChange={handleInputChange}
                      disabled={loading} maxLength={30} autoComplete="username" placeholder="carlos.sindico" />
                  </div>
                </div>
                {campo('Telefone *', { id: 'telefone', type: 'tel', inputMode: 'numeric', maxLength: TAMANHO.telefone, autoComplete: 'tel', placeholder: '(00) 00000-0000' })}
                <p className="nc-aviso full-width">
                  O @ é como o Master do condomínio encontra você. Só letras, números, ponto e sublinhado.
                </p>
                <div className="nc-form-group">
                  <label className="nc-label" htmlFor="tipoDocumento">Documento *</label>
                  <select id="tipoDocumento" className="nc-select" value={formData.tipoDocumento} onChange={handleInputChange} disabled={loading}>
                    <option value="CPF">CPF (pessoa física)</option>
                    <option value="CNPJ">CNPJ (sua empresa)</option>
                  </select>
                </div>
                {campo(`${formData.tipoDocumento} *`, {
                  id: 'documento', type: 'text', inputMode: 'numeric',
                  maxLength: formData.tipoDocumento === 'CPF' ? TAMANHO.cpf : TAMANHO.cnpj,
                  placeholder: formData.tipoDocumento === 'CPF' ? '000.000.000-00' : '00.000.000/0000-00',
                })}
                <p className="nc-aviso full-width">
                  O Master vê este documento ao nomear você, para confirmar quem é.
                </p>
              </div>

              <div className="nc-divider"></div>

              <div className="nc-section-header">
                <KeyRound size={18} />
                <h3>Acesso</h3>
              </div>
              <div className="nc-form-grid">
                {campo('E-mail (login) *', { id: 'email', type: 'email', maxLength: TAMANHO.email, autoComplete: 'email', placeholder: 'seu@email.com' }, 'full-width')}
                {campo('Senha *', { id: 'senha', type: 'password', autoComplete: 'new-password', placeholder: 'Mínimo 6 caracteres' })}
                {campo('Confirmar senha *', { id: 'confirmarSenha', type: 'password', autoComplete: 'new-password', placeholder: 'Repita a senha' })}
              </div>

              <div className="nc-info-text">
                <Info size={16} />
                <span>A foto do perfil você coloca depois, em Perfil.</span>
              </div>

              <button type="submit" className="nc-btn-primary" disabled={loading}>
                {loading ? <Loader2 className="nc-icon-spin" size={20} /> : 'Criar conta'}
              </button>

              <p className="nc-rodape">
                Já tem uma conta? <Link to="/login">Voltar ao login</Link>
              </p>
            </form>
          )}
        </div>
      </div>
    </div>
  );
};

export default CadastroGestor;
