const check=r=>{if(r.error)throw r.error;return r.data};
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
export async function renderAccount(root,db,user){
 root.innerHTML='<h1>Account settings</h1><section class="panel"><h2>Privacy and terms</h2><p><a href="privacy.html">Privacy notice</a> · <a href="terms.html">Terms of use</a></p></section><div id="deletion"></div>';
 const box=root.querySelector('#deletion');
 try{const row=check(await db.from('hub_deletion_requests').select('requested_at').eq('user_id',user.id).maybeSingle());
 box.innerHTML='<section class="panel"><h2>Request account deletion</h2><p>Deletion is processed manually by the Hub administrator. Your account and linked learning data will be removed after processing. It cannot be undone. If you are an administrator, arrange an ownership handover first.</p>'+(row?'<p>Request pending since '+esc(new Date(row.requested_at).toLocaleString())+'</p><button id="cancel-delete" type="button" class="secondary">Cancel request</button>':'<form id="request-delete"><label>Type DELETE to confirm<input name="confirm" required autocomplete="off"></label><button>Request deletion</button></form>')+'<p id="delete-status" role="status"></p></section>';
 const action=async fn=>{try{await fn();await renderAccount(root,db,user)}catch(e){box.querySelector('#delete-status').textContent=e.message||String(e)}};
 box.querySelector('#request-delete')?.addEventListener('submit',e=>{e.preventDefault();e.stopPropagation();if(new FormData(e.target).get('confirm')!=='DELETE'){box.querySelector('#delete-status').textContent='Type DELETE exactly.';return;}const b=e.target.querySelector('button');b.disabled=true;action(async()=>{try{check(await db.from('hub_deletion_requests').insert({user_id:user.id}))}finally{b.disabled=false}})});
 box.querySelector('#cancel-delete')?.addEventListener('click',()=>action(async()=>check(await db.from('hub_deletion_requests').delete().eq('user_id',user.id))));
 }catch(e){box.innerHTML='<p>Deletion requests are not available yet. Ask the administrator to activate Phase 11.</p>';}
}
export async function renderDeletionQueue(root,db){
 root.innerHTML='<h1>Account deletion queue</h1><p>Administrator only. Verify each request in Supabase before processing. Never delete the last administrator. See the launch instructions for the manual workflow.</p>';
 try{const rows=check(await db.from('hub_deletion_requests').select('user_id,requested_at').order('requested_at').limit(100));root.insertAdjacentHTML('beforeend',rows.length?rows.map(r=>'<section class="panel"><p>User UID: <code>'+esc(r.user_id)+'</code></p><p>Requested: '+esc(new Date(r.requested_at).toLocaleString())+'</p></section>').join(''):'<p>No pending requests.</p>');}catch(e){root.insertAdjacentHTML('beforeend','<p>Deletion queue is unavailable. Check the migration and permissions.</p>');}
}
