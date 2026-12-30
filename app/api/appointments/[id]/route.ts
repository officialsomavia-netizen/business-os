import {NextRequest,NextResponse} from "next/server";import {createSupabaseServerClient} from "@/lib/supabase/server";
type Context={params:Promise<{id:string}>};
export async function PATCH(request:NextRequest,context:Context){
 try{const supabase=await createSupabaseServerClient();const{data:{user}}=await supabase.auth.getUser();if(!user)return NextResponse.json({error:"UNAUTHENTICATED"},{status:401});
 const{id}=await context.params;const body=await request.json();if(typeof body.tenantId!=="string"||typeof body.startsAt!=="string"||!Number.isFinite(Date.parse(body.startsAt)))return NextResponse.json({error:"INVALID_RESCHEDULE_INPUT"},{status:400});
 const{data,error}=await supabase.rpc("reschedule_booking",{p_tenant_id:body.tenantId,p_appointment_id:id,p_new_starts_at:body.startsAt,p_new_staff_id:typeof body.staffId==="string"?body.staffId:null});
 if(error)return NextResponse.json({error:error.message},{status:422});return NextResponse.json({id:data},{headers:{"Cache-Control":"no-store"}});
 }catch{return NextResponse.json({error:"REQUEST_FAILED"},{status:400});}
}
export async function DELETE(request:NextRequest,context:Context){
 try{const supabase=await createSupabaseServerClient();const{data:{user}}=await supabase.auth.getUser();if(!user)return NextResponse.json({error:"UNAUTHENTICATED"},{status:401});
 const{id}=await context.params;const body=await request.json().catch(()=>({}));if(typeof body.tenantId!=="string")return NextResponse.json({error:"TENANT_REQUIRED"},{status:400});
 const{data,error}=await supabase.rpc("cancel_booking",{p_tenant_id:body.tenantId,p_appointment_id:id,p_reason:typeof body.reason==="string"?body.reason.slice(0,500):null});
 if(error)return NextResponse.json({error:error.message},{status:422});return NextResponse.json({id:data,status:"cancelled"},{headers:{"Cache-Control":"no-store"}});
 }catch{return NextResponse.json({error:"REQUEST_FAILED"},{status:400});}
}