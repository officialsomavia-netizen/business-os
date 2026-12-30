import { useEffect, useMemo, useState } from 'react';
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { CalendarDays, Plus, Users, LogOut, RefreshCw, X, Clock3, Scissors, Search, Check, AlertCircle } from 'lucide-react';

type Tenant={id:string;name:string;timezone:string};
type Customer={id:string;full_name:string;phone_e164:string|null};
type Service={id:string;name:string;price_amount:number;price_type:'fixed'|'starting_at'|'quote';duration_minutes:number;is_protein:boolean};
type Staff={id:string;display_name:string};
type Appointment={id:string;customer_id:string;service_id:string;staff_id:string;starts_at:string;ends_at:string;status:string;price_amount:number;customer_note:string|null;customers?:Customer;services?:Service;staff?:Staff};
const url=import.meta.env.VITE_SUPABASE_URL as string|undefined;
const key=import.meta.env.VITE_SUPABASE_ANON_KEY as string|undefined;
const supabase:SupabaseClient|null=url&&key?createClient(url,key):null;
const todayLocal=()=>{const d=new Date();const y=d.getFullYear(),m=String(d.getMonth()+1).padStart(2,'0'),day=String(d.getDate()).padStart(2,'0');return `${y}-${m}-${day}`;};
const time=(v:string)=>new Intl.DateTimeFormat('ar-MA',{hour:'2-digit',minute:'2-digit'}).format(new Date(v));
const money=(v:number)=>new Intl.NumberFormat('ar-MA',{style:'currency',currency:'MAD',maximumFractionDigits:0}).format(v);
const err=(e:unknown)=>e instanceof Error?e.message:'وقع خطأ غير متوقع';

export default function App(){
 const [session,setSession]=useState<any>(null),[email,setEmail]=useState(''),[password,setPassword]=useState('');
 const [tenant,setTenant]=useState<Tenant|null>(null),[tenants,setTenants]=useState<Tenant[]>([]);
 const [appointments,setAppointments]=useState<Appointment[]>([]),[customers,setCustomers]=useState<Customer[]>([]),[services,setServices]=useState<Service[]>([]),[staff,setStaff]=useState<Staff[]>([]);
 const [loading,setLoading]=useState(false),[notice,setNotice]=useState(''),[error,setError]=useState('');
 const [modal,setModal]=useState<'customer'|'booking'|'reschedule'|null>(null),[selected,setSelected]=useState<Appointment|null>(null),[search,setSearch]=useState('');
 const [customerName,setCustomerName]=useState(''),[phone,setPhone]=useState('');
 const [customerId,setCustomerId]=useState(''),[serviceId,setServiceId]=useState(''),[staffId,setStaffId]=useState(''),[start,setStart]=useState(''),[duration,setDuration]=useState('180'),[quote,setQuote]=useState(''),[note,setNote]=useState('');
 const [cancelReason,setCancelReason]=useState('');
 useEffect(()=>{if(!supabase)return;supabase.auth.getSession().then(({data})=>setSession(data.session));const {data:{subscription}}=supabase.auth.onAuthStateChange((_e,s)=>setSession(s));return()=>subscription.unsubscribe();},[]);
 useEffect(()=>{if(session&&supabase)loadTenants();else{setTenant(null);setAppointments([]);}},[session]);
 useEffect(()=>{if(tenant)loadAll();},[tenant?.id]);
 async function loadTenants(){if(!supabase)return;setLoading(true);setError('');const {data,error}=await supabase.from('memberships').select('tenant_id,tenants(id,name,timezone)').eq('status','active');if(error){setError(error.message);setLoading(false);return;}const list=(data||[]).map((x:any)=>x.tenants).filter(Boolean) as Tenant[];setTenants(list);if(list.length===1)setTenant(list[0]);setLoading(false);}
 async function loadAll(){if(!supabase||!tenant)return;setLoading(true);setError('');const day=todayLocal();const from=new Date(day+'T00:00:00');const to=new Date(day+'T23:59:59.999');
 const [a,c,s,st]=await Promise.all([
  supabase.from('appointments').select('id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount,customer_note,customers(id,full_name,phone_e164),services(id,name,price_amount,price_type,duration_minutes,is_protein),staff(id,display_name)').eq('tenant_id',tenant.id).gte('starts_at',from.toISOString()).lte('starts_at',to.toISOString()).neq('status','cancelled').order('starts_at'),
  supabase.from('customers').select('id,full_name,phone_e164').eq('tenant_id',tenant.id).order('full_name'),
  supabase.from('services').select('id,name,price_amount,price_type,duration_minutes,is_protein').eq('tenant_id',tenant.id).eq('is_active',true).order('name'),
  supabase.from('staff').select('id,display_name').eq('tenant_id',tenant.id).eq('is_active',true).order('display_name')
 ]);
 const failure=[a.error,c.error,s.error,st.error].find(Boolean);if(failure)setError(failure.message);
 setAppointments((a.data||[]) as unknown as Appointment[]);setCustomers(c.data||[]);setServices(s.data||[]);setStaff(st.data||[]);setLoading(false);
 }
 async function signIn(e:React.FormEvent){e.preventDefault();if(!supabase)return;setLoading(true);setError('');const {error}=await supabase.auth.signInWithPassword({email,password});if(error)setError(error.message);setLoading(false);}
 async function signOut(){await supabase?.auth.signOut();setSession(null);}
 function openBooking(a?:Appointment){setSelected(a||null);setCustomerId(a?.customer_id||'');setServiceId(a?.service_id||'');setStaffId(a?.staff_id||'');setStart(a?new Date(a.starts_at).toISOString().slice(0,16):new Date(Date.now()+3600000).toISOString().slice(0,16));setDuration(String(a?Math.round((new Date(a.ends_at).getTime()-new Date(a.starts_at).getTime())/60000):180));setQuote(a?String(a.price_amount):'');setNote(a?.customer_note||'');setModal(a?'reschedule':'booking');}
 async function addCustomer(e:React.FormEvent){e.preventDefault();if(!supabase||!tenant)return;setLoading(true);const {data,error}=await supabase.from('customers').insert({tenant_id:tenant.id,full_name:customerName.trim(),phone_e164:phone.trim()||null}).select('id,full_name,phone_e164').single();if(error)setError(error.message);else{setCustomers(x=>[...x,data].sort((a,b)=>a.full_name.localeCompare(b.full_name)));setCustomerName('');setPhone('');setModal(null);setNotice('تزاد الزبون بنجاح');}setLoading(false);}
 async function saveBooking(e:React.FormEvent){e.preventDefault();if(!supabase||!tenant)return;setLoading(true);setError('');const svc=services.find(x=>x.id===serviceId);if(!svc){setError('اختار الخدمة');setLoading(false);return;}const args:any={p_tenant_id:tenant.id,p_customer_id:customerId,p_service_id:serviceId,p_staff_id:staffId,p_starts_at:new Date(start).toISOString(),p_customer_note:note||null};if(svc.is_protein){args.p_protein_duration_minutes=Number(duration);args.p_price_quote=Number(quote);}else if(svc.price_type!=='fixed'){args.p_price_quote=Number(quote);}
 const {error}=selected?await supabase.rpc('reschedule_booking',{p_tenant_id:tenant.id,p_appointment_id:selected.id,p_new_starts_at:new Date(start).toISOString(),p_new_staff_id:staffId}):await supabase.rpc('create_booking',args);
 if(error)setError(error.message);else{setModal(null);setNotice(selected?'تبدل الموعد بنجاح':'تسجل الحجز بنجاح');await loadAll();}setLoading(false);}
 async function cancelBooking(a:Appointment){if(!supabase||!tenant)return;const reason=window.prompt('سبب الإلغاء (اختياري):')||'';if(!window.confirm('واش متأكد بغيتي تلغي هاد الموعد؟'))return;setLoading(true);const {error}=await supabase.rpc('cancel_booking',{p_tenant_id:tenant.id,p_appointment_id:a.id,p_reason:reason});if(error)setError(error.message);else{setNotice('تلغى الموعد');await loadAll();}setLoading(false);}
 const filtered=useMemo(()=>appointments.filter(a=>{const q=search.trim().toLowerCase();return !q||(a.customers?.full_name||'').toLowerCase().includes(q)||(a.staff?.display_name||'').toLowerCase().includes(q);}),[appointments,search]);
 const chosenService=services.find(x=>x.id===serviceId);
 if(!supabase)return <main className="center"><section className="panel"><h1>Business OS</h1><p>خاص إعداد اتصال Supabase قبل تشغيل التطبيق.</p><code>VITE_SUPABASE_URL<br/>VITE_SUPABASE_ANON_KEY</code><p className="muted">نسخ web/.env.example إلى web/.env.local وعمّر القيم من إعدادات المشروع.</p></section></main>;
 if(!session)return <main className="auth"><div className="brand"><span className="brand-mark">B</span><div><b>Business OS</b><small>تسيير مشروعك، ببساطة</small></div></div><form className="panel login" onSubmit={signIn}><div className="eyebrow">مرحبا بعودتك</div><h1>دخول للحساب</h1><label>البريد الإلكتروني<input type="email" value={email} onChange={e=>setEmail(e.target.value)} required autoComplete="username" /></label><label>كلمة المرور<input type="password" value={password} onChange={e=>setPassword(e.target.value)} required autoComplete="current-password"/></label><button className="primary" disabled={loading}>{loading?'كنسجلو الدخول…':'دخول'}</button>{error&&<p className="error">{error}</p>}</form><p className="foot">آمن • خاص • متعدد الفروع</p></main>;
 if(!tenant)return <main className="center"><section className="panel"><h1>اختار النشاط</h1><p className="muted">الحساب ديالك مرتبط بهاد الأنشطة.</p>{tenants.map(t=><button className="tenant" key={t.id} onClick={()=>setTenant(t)}>{t.name}<span>فتح ←</span></button>)}{!tenants.length&&!loading&&<p>ما كاين حتى نشاط مربوط بهاد الحساب. خاص إنشاء النشاط الأول من Supabase onboarding.</p>}<button className="text-btn" onClick={signOut}>تسجيل الخروج</button>{error&&<p className="error">{error}</p>}</section></main>;
 return <main className="app-shell"><header className="topbar"><div className="brand"><span className="brand-mark">B</span><div><b>Business OS</b><small>{tenant.name}</small></div></div><div className="top-actions"><span className="today">{new Intl.DateTimeFormat('ar-MA',{weekday:'long',day:'numeric',month:'long'}).format(new Date())}</span><button className="icon-btn" onClick={loadAll} aria-label="تحديث"><RefreshCw size={18}/></button><button className="icon-btn" onClick={signOut} aria-label="خروج"><LogOut size={18}/></button></div></header>
 <section className="welcome"><div><div className="eyebrow">لوحة التحكم</div><h1>نهارك مبروك 👋</h1><p>هادي هي المواعيد ديال اليوم.</p></div><button className="primary add-main" onClick={()=>openBooking()}><Plus size={18}/> حجز جديد</button></section>
 {error&&<div className="alert"><AlertCircle size={17}/>{error}</div>}{notice&&<div className="success" onClick={()=>setNotice('')}><Check size={16}/>{notice}<X size={15}/></div>}
 <section className="stats"><div className="stat"><span>مواعيد اليوم</span><b>{appointments.length}</b><CalendarDays/></div><div className="stat"><span>الزبناء</span><b>{customers.length}</b><Users/></div><div className="stat"><span>الخدمات</span><b>{services.length}</b><Scissors/></div></section>
 <section className="section-head"><div><h2>برنامج اليوم</h2><p>المواعيد مرتبة حسب التوقيت</p></div><div className="search"><Search size={16}/><input placeholder="قلب على زبون أو موظف" value={search} onChange={e=>setSearch(e.target.value)}/></div></section>
 <section className="appointments">{loading&&<div className="empty">كنحدّثو البيانات…</div>}{!loading&&!filtered.length&&<div className="empty"><CalendarDays size={30}/><b>ما كاين حتى موعد اليوم</b><span>يمكن ليك تزيد أول حجز دابا.</span><button className="primary" onClick={()=>openBooking()}>حجز جديد</button></div>}
 {filtered.map(a=><article className="appointment" key={a.id}><div className="time-col"><b>{time(a.starts_at)}</b><span>{time(a.ends_at)}</span></div><div className="appt-body"><div className="appt-title"><b>{a.customers?.full_name||'زبون'}</b><span className={'status '+a.status}>{a.status==='pending'?'في الانتظار':a.status==='confirmed'?'مؤكد':a.status==='in_progress'?'جاري':'مكتمل'}</span></div><div className="details"><span>{a.services?.name}</span><i>•</i><span>{a.staff?.display_name}</span><i>•</i><b>{money(a.price_amount)}</b></div>{a.customer_note&&<p className="note">{a.customer_note}</p>}<div className="appt-actions"><button onClick={()=>openBooking(a)}>تعديل الموعد</button><button className="danger-link" onClick={()=>cancelBooking(a)}>إلغاء</button></div></div></article>)}</section>
 <nav className="bottom-nav"><button className="active"><CalendarDays/>المواعيد</button><button onClick={()=>setModal('customer')}><Users/>الزبناء</button><button onClick={()=>openBooking()}><Plus/>حجز</button></nav>
 {modal&&<div className="overlay" onClick={()=>setModal(null)}><section className="modal" onClick={e=>e.stopPropagation()}><div className="modal-head"><div><div className="eyebrow">{modal==='customer'?'إضافة زبون':modal==='booking'?'موعد جديد':'تعديل الموعد'}</div><h2>{modal==='customer'?'بيانات الزبون':modal==='booking'?'إنشاء حجز':'تغيير وقت الحجز'}</h2></div><button className="icon-btn" onClick={()=>setModal(null)}><X/></button></div>
 {modal==='customer'?<form onSubmit={addCustomer}><label>الاسم الكامل<input value={customerName} onChange={e=>setCustomerName(e.target.value)} required/></label><label>رقم الهاتف<input inputMode="tel" value={phone} onChange={e=>setPhone(e.target.value)} placeholder="+212…"/></label><button className="primary" disabled={loading}>حفظ الزبون</button></form>:<form onSubmit={saveBooking}>
 <label>الزبون<select required value={customerId} onChange={e=>setCustomerId(e.target.value)}><option value="">اختار الزبون</option>{customers.map(c=><option key={c.id} value={c.id}>{c.full_name} {c.phone_e164||''}</option>)}</select></label>
 <label>الخدمة<select required value={serviceId} disabled={!!selected} onChange={e=>setServiceId(e.target.value)}><option value="">اختار الخدمة</option>{services.map(s=><option key={s.id} value={s.id}>{s.name} — {s.price_type==='fixed'?money(s.price_amount):'الثمن حسب الحالة'}</option>)}</select></label>
 <label>الموظف<select required value={staffId} onChange={e=>setStaffId(e.target.value)}><option value="">اختار الموظف</option>{staff.map(s=><option key={s.id} value={s.id}>{s.display_name}</option>)}</select></label>
 <label>تاريخ ووقت البداية<input type="datetime-local" required value={start} onChange={e=>setStart(e.target.value)}/></label>
 {chosenService?.is_protein&&<><label>مدة البروتين بالدقائق (120–240)<input type="number" min="120" max="240" step="30" value={duration} onChange={e=>setDuration(e.target.value)} required/></label><label>الثمن النهائي (درهم)<input type="number" min={chosenService.price_amount} value={quote} onChange={e=>setQuote(e.target.value)} required/></label></>}
 {chosenService&&chosenService.price_type!=='fixed'&&!chosenService.is_protein&&<label>الثمن المتفق عليه (درهم)<input type="number" min={chosenService.price_amount} value={quote} onChange={e=>setQuote(e.target.value)} required/></label>}
 <label>ملاحظة (اختياري)<textarea value={note} onChange={e=>setNote(e.target.value)} rows={2}/></label>
 {selected&&<p className="muted">تغيير الموعد كيحافظ على نفس الخدمة والمدة والثمن.</p>}
 <button className="primary" disabled={loading}>{loading?'كنحفظو…':selected?'حفظ التعديل':'تأكيد الحجز'}</button>
 </form>}</section></div>}
 </main>;
}
