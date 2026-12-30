import Link from "next/link";import {redirect} from "next/navigation";import{CalendarDays,Users,Scissors,MessageSquare,Package,Wallet,ArrowUpLeft,Clock3}from"lucide-react";import{createSupabaseServerClient}from"@/lib/supabase/server";
export const dynamic="force-dynamic";
export default async function HomePage(){
 let supabase;try{supabase=await createSupabaseServerClient();}catch{return <SetupNotice/>;}
 const{data:{user}}=await supabase.auth.getUser();if(!user)redirect("/login");
 const{data:memberships,error:membershipError}=await supabase.from("memberships").select("tenant_id,role,tenants(id,name,timezone)").eq("user_id",user.id).eq("status","active");
 if(membershipError)return <SetupNotice message="تعذر تحميل مساحة العمل. تحقق من إعداد قاعدة البيانات وسياسات الصلاحيات."/>;
 const membership=memberships?.[0];if(!membership)redirect('/onboarding');
 const tenantId=membership.tenant_id;const now=new Date();const from=new Date(now);from.setHours(0,0,0,0);const to=new Date(from);to.setDate(to.getDate()+1);
 const[{count:todayCount},{count:pendingCount},{data:appointments},{count:customersCount},{count:servicesCount}]=await Promise.all([
 supabase.from("appointments").select("*",{count:"exact",head:true}).eq("tenant_id",tenantId).gte("starts_at",from.toISOString()).lt("starts_at",to.toISOString()).neq("status","cancelled"),
 supabase.from("appointments").select("*",{count:"exact",head:true}).eq("tenant_id",tenantId).eq("status","pending"),
 supabase.from("appointments").select("id,starts_at,status,price_amount,customers(full_name),services(name),staff(display_name)").eq("tenant_id",tenantId).gte("starts_at",from.toISOString()).lt("starts_at",to.toISOString()).order("starts_at").limit(8),
 supabase.from("customers").select("*",{count:"exact",head:true}).eq("tenant_id",tenantId),
 supabase.from("services").select("*",{count:"exact",head:true}).eq("tenant_id",tenantId).eq("is_active",true)
 ]);
 const tenant=Array.isArray(membership.tenants)?membership.tenants[0]:membership.tenants;
 const tiles=[{label:"مواعيد اليوم",value:todayCount??0,icon:CalendarDays},{label:"في انتظار التأكيد",value:pendingCount??0,icon:Clock3},{label:"الزبناء",value:customersCount??0,icon:Users},{label:"الخدمات النشيطة",value:servicesCount??0,icon:Scissors}];
 return <main className="shell"><aside className="sidebar"><div className="brand"><span className="brand-mark">B</span><div><b>Business OS</b><small>إدارة أعمالك بذكاء</small></div></div><nav><Link className="nav-active" href="/"><CalendarDays size={18}/> نظرة عامة</Link><Link href="/calendar"><CalendarDays size={18}/> المواعيد</Link><Link href="/customers"><Users size={18}/> الزبناء</Link><Link href="/services"><Scissors size={18}/> الخدمات والموظفون</Link><Link href="/inbox"><MessageSquare size={18}/> صندوق الرسائل</Link><Link href="/inventory"><Package size={18}/> المخزون</Link><Link href="/finance"><Wallet size={18}/> المالية</Link></nav><div className="sidebar-bottom"><span className="online-dot"/> اتصال آمن بحساب المؤسسة</div></aside>
 <section className="main-panel"><header className="topbar"><div><p className="eyebrow">مساحة العمل</p><h1>{tenant?.name??"Business workspace"}</h1></div><div className="user-chip"><span>{user.email?.slice(0,1).toUpperCase()??"U"}</span><div><b>{user.email}</b><small>{membership.role}</small></div></div></header>
 <div className="welcome"><div><p>لوحة التحكم</p><h2>نهارك مبروك 👋</h2><span>ها هي نظرة سريعة على النشاط ديال اليوم.</span></div><Link className="primary-button" href="/calendar">عرض المواعيد <ArrowUpLeft size={16}/></Link></div>
 <div className="stats-grid">{tiles.map(tile=><article className="stat-card" key={tile.label}><div className="stat-icon"><tile.icon size={19}/></div><span>{tile.label}</span><strong>{tile.value}</strong></article>)}</div>
 <section className="panel-card"><div className="section-heading"><div><h3>مواعيد اليوم</h3><p>المواعيد المسجلة فهاد النهار</p></div><Link href="/calendar">عرض الكل <ArrowUpLeft size={14}/></Link></div>
 {appointments?.length?<div className="appointment-list">{appointments.map((item:any)=><div className="appointment-row" key={item.id}><div className="time">{new Date(item.starts_at).toLocaleTimeString("ar-MA",{hour:"2-digit",minute:"2-digit"})}</div><div className="appointment-info"><b>{item.customers?.full_name??"زبون"}</b><span>{item.services?.name??"خدمة"} · {item.staff?.display_name??"الموظف"}</span></div><span className={"status status-"+item.status}>{statusLabel(item.status)}</span><b className="price">{Number(item.price_amount).toLocaleString("fr-MA")} DH</b></div>)}</div>:<div className="empty-state">ما كاين حتى موعد مسجل اليوم.</div>}</section>
 <p className="footnote">البيانات كتجي مباشرة من قاعدة بيانات المؤسسة وكتخضع لصلاحيات الحساب.</p></section></main>;
}
function statusLabel(s:string){return({pending:"في الانتظار",confirmed:"مؤكد",in_progress:"جاري",completed:"مكتمل",cancelled:"ملغى",no_show:"لم يحضر"}as Record<string,string>)[s]??s;}
function SetupNotice({message="خاص إعداد الاتصال بقاعدة البيانات. زيد مفاتيح Supabase حسب .env.example."}:{message?:string}){return <main className="center-screen"><div className="setup-card"><span className="brand-mark">B</span><h1>Business OS</h1><h2>إعداد مساحة العمل</h2><p>{message}</p></div></main>;}
function EmptyTenant(){return <main className="center-screen"><div className="setup-card"><h1>مرحبا بك فـ Business OS</h1><p>الحساب ديالك مازال ما مرتبط حتى بمؤسسة. تهيئة المؤسسة عبر onboarding غادي تتضاف فالمرحلة التالية.</p><Link className="primary-button" href="/login">العودة لتسجيل الدخول</Link></div></main>;}