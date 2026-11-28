import {url,publishableKey} from './config.js';
import {createClient} from 'https://esm.sh/@supabase/supabase-js@2.49.4';
const status=document.querySelector('#recovery-status'),panel=document.querySelector('#recovery-panel'),form=document.querySelector('#recovery-form');
const initial=new URLSearchParams(location.hash.slice(1));
const expected=initial.get('type')==='recovery' && !!initial.get('access_token');
let allowed=false;
const db=createClient(url,publishableKey);
db.auth.onAuthStateChange((event,session)=>{
 if(event==='PASSWORD_RECOVERY'&&session&&expected){allowed=true;panel.hidden=false;status.textContent='Choose a new password for your Hub account.';}
});
try{await db.auth.getSession();if(!allowed){status.textContent='This recovery link is invalid or expired. Return to login and request a new link.';}}catch{status.textContent='Unable to verify recovery link. Request a new one.';}
form.addEventListener('submit',async e=>{e.preventDefault();if(!allowed)return;const d=new FormData(form),button=form.querySelector('button');if(d.get('password')!==d.get('confirm')){status.textContent='Passwords do not match.';return;}button.disabled=true;try{const r=await db.auth.updateUser({password:d.get('password')});if(r.error)throw r.error;allowed=false;panel.hidden=true;form.reset();const out=await db.auth.signOut({scope:'global'});status.textContent=out.error?'Password updated. Sign out manually before signing in again.':'Password updated. Return to login and sign in again.';}catch(err){status.textContent=err.message||'Password could not be updated.';button.disabled=false;}});
