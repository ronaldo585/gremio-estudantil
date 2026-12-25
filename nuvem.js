'use strict';
// Ligação do site com o Supabase: contas, sessões e banco.
const nuvem=(()=>{
  const {url='',chave=''}=window.GREMIO_CONFIG||{};
  const fail=(message,status)=>Object.assign(Error(message),{status});
  let problem='',client=null;
  const legacyRole=()=>{try{return JSON.parse(atob(chave.split('.')[1].replace(/-/g,'+').replace(/_/g,'/'))).role}catch{return ''}};
  if(chave.startsWith('sb_secret_')||legacyRole()==='service_role')problem='PERIGO: a chave colocada no config.js é secreta. Troque pela chave "publishable" e gere uma nova chave secreta no Supabase.';
  else if(!/^https:\/\/[a-z0-9]+\.supabase\.co\/?$/.test(url)||!chave||chave.includes('COLE_AQUI'))problem='Falta ligar o site ao Supabase. Preencha o arquivo config.js, como explica o LEIA-ME.';
  else client=supabase.createClient(url.replace(/\/$/,''),chave,{auth:{storageKey:'gremio-conta',detectSessionInUrl:false},global:{fetch:(input,init={})=>{const limit=AbortSignal.timeout(20000);return fetch(input,{...init,signal:init.signal?AbortSignal.any([init.signal,limit]):limit})}}});

  const messages={invalid_credentials:'E-mail ou senha incorretos.',user_already_exists:'Já existe uma conta com este e-mail. Tente entrar.',email_exists:'Já existe uma conta com este e-mail. Tente entrar.',email_address_invalid:'Informe um e-mail válido.',validation_failed:'Confira o e-mail e a senha.',weak_password:'Escolha uma senha mais forte, com letras e números.',same_password:'A nova senha precisa ser diferente da atual.',signup_disabled:'Os cadastros estão desativados no Supabase.',email_provider_disabled:'O login por e-mail está desativado no Supabase.',over_request_rate_limit:'Muitas tentativas. Aguarde alguns minutos e tente novamente.',over_email_send_rate_limit:'Desative a opção "Confirm email" no Supabase, como explica o LEIA-ME.',email_address_not_authorized:'Desative a opção "Confirm email" no Supabase, como explica o LEIA-ME.',email_not_confirmed:'Este e-mail não foi confirmado. Avise o administrador do grêmio.'};
  function authError(error){
    if(error.status===429)return fail(messages[error.code]||messages.over_request_rate_limit,429);
    return fail(messages[error.code]||(error.status?'Não foi possível concluir. Tente novamente.':'Não foi possível conectar ao servidor. Confira sua internet e tente novamente.'),error.status);
  }
  function ready(){if(problem)throw fail(problem)}
  async function rpc(name,args){
    ready();
    const {data,error,status}=await client.rpc(name,args);
    if(!error)return data;
    if(/^PT\d{3}$/.test(error.code||''))throw fail(error.message,Number(error.code.slice(2)));
    if(status===401||error.code==='42501')throw fail('Entre na sua conta para continuar.',401);
    if(error.code==='PGRST202')throw fail('O banco ainda não foi preparado. Execute o arquivo supabase.sql no Supabase.');
    throw fail(status?'O serviço está temporariamente indisponível. Seus dados não foram apagados. Tente novamente.':'Não foi possível conectar ao servidor. Confira sua internet e tente novamente.',status);
  }
  const leave=()=>client.auth.signOut({scope:'local'}).catch(()=>{});
  // Devolve o perfil somente de quem já foi liberado.
  async function profile(){
    ready();
    const {data}=await client.auth.getSession();
    if(!data.session)return null;
    let member;
    try{member=await rpc('gremio_perfil')}catch(error){if(error.status!==401)throw error}
    if(member?.status==='active')return member;
    await leave();
    return null;
  }
  async function enter(){
    const member=await rpc('gremio_perfil');
    if(member?.status==='active')return member;
    await leave();
    if(member?.status==='pending')throw fail('Seu cadastro ainda aguarda a liberação do administrador do grêmio.',403);
    if(member)throw fail('Esta conta está bloqueada. Fale com o administrador do grêmio.',403);
    throw fail('Esta conta não faz parte do grêmio.',403);
  }
  return {
    rpc,profile,
    async login(email,password){ready();const {error}=await client.auth.signInWithPassword({email:email.trim(),password});if(error)throw authError(error);return enter()},
    async signup({name,director,email,password}){
      ready();
      const {data,error}=await client.auth.signUp({email:email.trim(),password,options:{data:{app:'gremio',name:name.trim(),director}}});
      if(error)throw authError(error);
      if(!data.session)throw fail('A conta foi criada, mas o Supabase está exigindo confirmação por e-mail. O responsável precisa desativar "Confirm email", como explica o LEIA-ME.');
      const member=await rpc('gremio_perfil');
      if(!member){await leave();throw fail('O banco ainda não foi preparado. Execute o arquivo supabase.sql no Supabase.')}
      if(member.status==='active')return true;
      await leave();return false;
    },
    async logout(){await client.auth.signOut({scope:'local'})},
    async changePassword(current,password){
      const {data}=await client.auth.getSession();
      if(!data.session)throw fail('Entre novamente para continuar.',401);
      const check=await client.auth.signInWithPassword({email:data.session.user.email,password:current});
      if(check.error)throw check.error.code==='invalid_credentials'?fail('A senha atual está incorreta.',400):authError(check.error);
      const {error}=await client.auth.updateUser({password,current_password:current});
      if(error)throw authError(error);
      const others=await client.auth.signOut({scope:'others'});
      if(others.error)throw fail('A senha foi trocada, mas não foi possível desconectar os outros aparelhos.');
    }
  };
})();
