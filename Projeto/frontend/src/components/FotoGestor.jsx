import React, { useRef, useState } from 'react';
import { Camera, Loader2 } from 'lucide-react';
import { supabase } from '../backend/supabaseClient';
import { fotoRetrato } from '../utils/imagem';
import { useAuth } from '../contexts/AuthContext';

// Foto do Gestor de condomínios: quadrada 400x400, na pasta pública gestores/<id>/foto.jpg.
// O endereço público (com ?v= para o navegador não mostrar a antiga) fica em sindicos_profissionais.foto.
export default function FotoGestor() {
  const { currentUser, refreshProfile } = useAuth();
  const entrada = useRef(null);
  const [enviando, setEnviando] = useState(false);
  const [erro, setErro] = useState(null);

  const escolher = async (e) => {
    const arquivo = e.target.files?.[0];
    e.target.value = '';
    if (!arquivo) return;
    setEnviando(true);
    setErro(null);
    try {
      const base64 = await fotoRetrato(arquivo, 400, 400);
      const blob = await (await fetch(base64)).blob();
      const caminho = `${currentUser.id}/foto.jpg`;
      const { error: erroEnvio } = await supabase.storage.from('gestores')
        .upload(caminho, blob, { contentType: 'image/jpeg', upsert: true });
      if (erroEnvio) throw erroEnvio;
      const { data } = supabase.storage.from('gestores').getPublicUrl(caminho);
      const { error: erroPerfil } = await supabase.from('sindicos_profissionais')
        .update({ foto: `${data.publicUrl}?v=${Date.now()}` }).eq('id', currentUser.id);
      if (erroPerfil) throw erroPerfil;
      await refreshProfile();
    } catch (falha) {
      console.error('Erro ao trocar a foto:', falha);
      setErro('Não foi possível salvar a foto. Tente outra imagem (JPG ou PNG).');
    } finally {
      setEnviando(false);
    }
  };

  return (
    <div className="saas-form-group">
      <label className="saas-label">Foto do perfil</label>
      <input ref={entrada} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={escolher} />
      <button type="button" className="btn-saas-secondary" onClick={() => entrada.current?.click()} disabled={enviando}>
        {enviando ? <Loader2 size={16} className="janela-girando" /> : <Camera size={16} />}
        {currentUser?.foto ? ' Trocar foto' : ' Adicionar foto'}
      </button>
      {erro && <p role="alert" style={{ color: '#dc2626', fontSize: '0.8rem', marginTop: '0.4rem' }}>{erro}</p>}
    </div>
  );
}
