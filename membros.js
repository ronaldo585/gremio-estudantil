'use strict';
// Tela do administrador: liberar, bloquear e ajudar membros a recuperar a senha.
const directors=['Presidente','Vice-Presidente','Secretaria','Pres. Líderes de Turma','Diretor de Cultura','Dir. Saúde e Meio Amb.','Diretor de Esportes','Diretora Social','Tesoureiros','Diretor de Imprensa','Dir. Políticas Educacionais'];
const list=document.getElementById('members'),status=document.getElementById('auth-feedback');
function feedback(text,ok=false){status.textContent=text;status.classList.toggle('ok',ok)}
function node(tag,text,className){const el=document.createElement(tag);if(text!==undefined)el.textContent=text;if(className)el.className=className;return el}
let me='';
async function api(name,args){
  try{return await nuvem.rpc(name,args)}
  catch(error){if(error.status===401)location.replace('login.html');if(error.status===403)location.replace('index.html');throw error}
}
async function act(member,data,done,question){
  if(question&&!confirm(question)){return}
  list.querySelectorAll('button,select').forEach(el=>el.disabled=true);
  let result;
  try{result=await api('gremio_alterar_membro',{p_id:member.id,p_action:data.action,p_director:data.director||null});feedback(done,true)}catch(error){feedback(error.message)}
  await load(true);
  if(result?.code)showCode(member,result.code);
}
function showCode(member,code){
  const box=node('div',undefined,'code');
  box.append(node('span',`Código de ${member.name}:`),node('strong',code),node('span','Entregue somente a essa pessoa. Ela deve abrir "Esqueci minha senha" e usar o código em até 24 horas. Ele não aparece de novo.'));
  document.getElementById('member-'+member.id)?.append(box);
}
function button(text,onclick,className){const b=node('button',text,className);b.type='button';b.onclick=onclick;return b}
function card(member){
  const item=node('article',undefined,'member'),actions=node('div',undefined,'member-actions');item.id='member-'+member.id;
  item.append(node('h3',member.name+(member.id===me?' (você)':'')),node('p',`${member.email} · ${member.director}${member.role==='admin'?' · Administrador':''}`));
  if(member.id===me)return item;
  if(member.status==='pending')actions.append(button('Liberar acesso',()=>act(member,{action:'approve'},`${member.name} já pode entrar.`),'approve'));
  if(member.status==='blocked')actions.append(button('Desbloquear',()=>act(member,{action:'approve'},`${member.name} pode entrar novamente.`)));
  const select=node('select');select.setAttribute('aria-label','Diretoria de '+member.name);
  directors.forEach(name=>select.append(new Option(name,name,false,name===member.director)));
  select.onchange=()=>act(member,{action:'director',director:select.value},'Diretoria atualizada.');actions.append(select);
  if(member.status==='active'){
    actions.append(button('Gerar código de senha',()=>act(member,{action:'reset'},'Código gerado.')));
    if(member.role==='admin')actions.append(button('Remover administrador',()=>act(member,{action:'demote'},`${member.name} não é mais administrador.`,`Remover ${member.name} da administração?`)));
    else actions.append(button('Tornar administrador',()=>act(member,{action:'promote'},`${member.name} agora é administrador.`,`${member.name} poderá liberar e bloquear qualquer membro, inclusive você. Continuar?`)));
    actions.append(button('Bloquear',()=>act(member,{action:'block'},`${member.name} foi bloqueado.`,`Bloquear ${member.name}? A pessoa perde o acesso na hora.`),'danger'));
  }else actions.append(button(member.status==='pending'?'Recusar':'Excluir conta',()=>act(member,{action:'remove'},'Conta removida.',`Remover a conta de ${member.name}? Os registros já feitos continuam no site.`),'danger'));
  item.append(actions);return item;
}
async function load(quiet){
  try{
    if(!me){const profile=await nuvem.profile();if(!profile){location.replace('login.html');return}me=profile.id}
    const members=await api('gremio_membros');list.replaceChildren();
    for(const [key,title,empty] of [['pending','Aguardando liberação','Ninguém aguardando.'],['active','Com acesso',''],['blocked','Bloqueados','']]){
      const group=members.filter(m=>m.status===key);if(!group.length&&!empty)continue;
      list.append(node('h2',`${title} (${group.length})`));
      if(group.length)group.forEach(m=>list.append(card(m)));else list.append(node('p',empty));
    }
    if(!quiet)feedback('');
  }catch(error){feedback(error.message)}
}
load();
