import{cookies}from"next/headers";
export async function getTenantContext(supabase:any,userId:string){
 const{data:memberships,error}=await supabase.from("memberships").select("tenant_id,role,tenants(id,name,timezone,max_concurrent_clients)").eq("user_id",userId).eq("status","active").order("created_at",{ascending:true});
 if(error)throw error;const list=memberships??[];const store=await cookies();const preferred=store.get("active_tenant_id")?.value;
 const membership=(preferred?list.find((m:any)=>m.tenant_id===preferred):null)??list[0]??null;
 return{membership,memberships:list};
}