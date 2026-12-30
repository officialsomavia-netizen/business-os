import Link from "next/link";import{notFound,redirect}from"next/navigation";import{createSupabaseServerClient}from"@/lib/supabase/server";import{CalendarDays,Users,Scissors,ArrowRight}from"lucide-react";
export const dynamic="force-dynamic";
const config:Record<string,{title:string;description:string;table:string;columns:string[]}>={
 calendar:{title:"المواعيد",description:"جدول المواعيد والحجوزات ديال المؤسسة.",table:"appointments",columns:["starts_at","status","price_amount"]},
 customers:{title:"الزبناء",description:"ملفات الزبناء ومعلومات التواصل والموافقة.",table:"customers",columns:["full_name","phone_e164","email"]},
 services:{title:"الخدمات",description:"الخدمات والأسعار والمدة المحددة لكل خدمة.",table:"services",columns:["name","price_amount","price_type","duration_minutes"]}
};
export default async function ModulePage({params}:{params:Promise<{section:string}>}){
 const{section}=await params;const item=config[section];if(!item)notFound();
 let supabase;try{supabase=await createSupabaseServerClient();}catch{return <main className="center-screen"><div className="setup-card"><h1>إعداد الاتصال مطلوب</h1><p>أضف إعدادات Supabase المحلية.</p></div></main>;}
 const{data:{user}}=await supabase.auth.getUser();if(!user)redirect("/login");
 const{data:memberships}=await supabase.from("memberships").select("tenant_id,role,tenants(name)").eq("user_id",user.id).eq("status","active");
 const membership=memberships?.[0];if(!membership)return <main className="center-screen"><div className="setup-card"><h1>لا توجد مؤسسة مرتبطة</h1><p>يلزم إنشاء المؤسسة أولا.</p></div></main>;
 const{data,error}=await supabase.from(item.table).select("*").eq("tenant_id",membership.tenant_id).order(item.table==="appointments"?"starts_at":"created_at",{ascending:item.table==="appointments"}).limit(100);
 const rows=(data??[]) as Record<string,unknown>[];
 return <main className="module-shell"><header className="module-header"><Link href="/" className="back-link"><ArrowRight size={16}/> لوحة التحكم</Link><span className="eyebrow">{String((Array.isArray(membership.tenants)?membership.tenants[0]:membership.tenants)?.name??"Business OS")}</span><h1>{item.title}</h1><p>{item.description}</p></header>
 {error?<div className="empty-state">تعذر تحميل البيانات. تحقق من صلاحيات الحساب.</div>:rows.length?<div className="data-table"><table><thead><tr>{item.columns.map(col=><th key={col}>{columnLabel(col)}</th>)}</tr></thead><tbody>{rows.map((row,i)=><tr key={String(row.id??i)}>{item.columns.map(col=><td key={col}>{formatValue(col,row[col])}</td>)}</tr>)}</tbody></table></div>:<div className="empty-state">مازال ما تسجلات حتى بيانات فهاد القسم.</div>}
 <p className="footnote">العرض للقراءة فهاد النسخة. عمليات التعديل كتدوز عبر API بصلاحيات السيرفر، وما كايناش كتابة مباشرة من الواجهة.</p></main>;
}
function columnLabel(k:string){return({starts_at:"وقت الموعد",status:"الحالة",price_amount:"الثمن (DH)",full_name:"الاسم الكامل",phone_e164:"الهاتف",email:"البريد الإلكتروني",name:"اسم الخدمة",price_type:"نوع التسعير",duration_minutes:"المدة (دقيقة)"}as Record<string,string>)[k]??k;}
function formatValue(k:string,v:unknown){if(v===null||v===undefined)return"—";if(k==="starts_at")return new Date(String(v)).toLocaleString("ar-MA");if(k==="price_amount")return Number(v).toLocaleString("fr-MA")+" DH";if(k==="status")return({pending:"في الانتظار",confirmed:"مؤكد",in_progress:"جاري",completed:"مكتمل",cancelled:"ملغى",no_show:"لم يحضر"}as Record<string,string>)[String(v)]??String(v);return String(v);}
