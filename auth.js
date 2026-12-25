'use strict';
// Telas de entrada, cadastro, recuperação de senha e "Minha conta".
const $=id=>document.getElementById(id);
function feedback(text,ok=false){$('auth-feedback').textContent=text;$('auth-feedback').classList.toggle('ok',ok)}
function handle(id,action,{confirmPassword=false}={}){
  const form=$(id);if(!form)return;
  form.onsubmit=async event=>{
    event.preventDefault();
    if(confirmPassword&&$('password').value!==$('confirm-password').value){feedback('As senhas não são iguais.');$('confirm-password').focus();return}
    if(confirmPassword&&new TextEncoder().encode($('password').value).length>72){feedback('A senha é longa demais. Use até 72 caracteres, com menos acentos.');return}
    const button=form.querySelector('button');button.disabled=true;feedback('Aguarde…',true);
    try{await started;await action(form)}catch(error){feedback(error.message)}finally{button.disabled=false}
  };
}
handle('login-form',async()=>{await nuvem.login($('email').value,$('password').value);location.replace('index.html')});
handle('signup-form',async form=>{
  const active=await nuvem.signup({name:$('name').value,director:$('profile-director').value,email:$('email').value,password:$('password').value});
  if(active){location.replace('index.html');return}
  form.reset();form.hidden=true;feedback('Cadastro enviado! Avise o administrador do grêmio para liberar seu acesso. Depois disso, é só entrar com seu e-mail e senha.',true);
},{confirmPassword:true});
handle('reset-form',async form=>{
  await nuvem.rpc('gremio_trocar_senha',{p_email:$('email').value,p_code:$('code').value,p_password:$('password').value});
  form.reset();form.hidden=true;feedback('Senha trocada. Agora você já pode entrar com a nova senha.',true);
},{confirmPassword:true});
handle('profile-form',async()=>{await nuvem.rpc('gremio_mudar_nome',{p_name:$('name').value});feedback('Nome atualizado.',true)});
handle('password-form',async form=>{
  await nuvem.changePassword($('current').value,$('password').value);
  form.reset();feedback('Senha trocada. Os outros aparelhos conectados foram desconectados.',true);
},{confirmPassword:true});
// Os formulários esperam esta verificação terminar, para ela não encerrar uma entrada recém-feita.
const started=(async()=>{
  const account=$('password-form');
  try{
    const profile=await nuvem.profile();
    if(!account){if(profile&&!$('reset-form'))location.replace('index.html');return}
    if(!profile){location.replace('login.html');return}
    $('name').value=profile.name;$('account-info').textContent=`${profile.email} · ${profile.director}${profile.role==='admin'?' · Administrador':''}`;
  }catch(error){feedback(error.message)}
})();
