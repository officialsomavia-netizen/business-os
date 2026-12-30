/// <reference lib="deno.ns" />
import{createClient}from"https://esm.sh/@supabase/supabase-js@2.49.1";
Deno.serve(async(request)=>{
 if(request.method==="OPTIONS")return new Response("ok",{headers:corsHeaders});
 if(request.method!=="POST")return json({error:"METHOD_NOT_ALLOWED"},405);
 const authorization=request.headers.get("Authorization");if(!authorization)return json({error:"UNAUTHENTICATED"},401);
 const url=Deno.env.get("SUPABASE_URL"),anon=Deno.env.get("SUPABASE_ANON_KEY"),version=Deno.env.get("META_GRAPH_API_VERSION");
 if(!url||!anon||!version)return json({error:"VERIFICATION_CONFIGURATION_MISSING"},503);
 const db=createClient(url,anon,{global:{headers:{Authorization:authorization}},auth:{persistSession:false,autoRefreshToken:false}});
 const{data:{user},error:userError}=await db.auth.getUser();if(userError||!user)return json({error:"UNAUTHENTICATED"},401);
 const body=await request.json().catch(()=>null);if(!body||typeof body.tenantId!=="string"||typeof body.connectionId!=="string")return json({error:"INVALID_REQUEST"},400);
 const{data:membership}=await db.from("memberships").select("role").eq("tenant_id",body.tenantId).eq("user_id",user.id).eq("status","active").maybeSingle();
 if(!membership||!["owner","manager"].includes(membership.role))return json({error:"MANAGER_PERMISSION_REQUIRED"},403);
 const{data:connection,error}=await db.from("channel_connections").select("id,channel,external_account_id,credential_secret_name").eq("tenant_id",body.tenantId).eq("id",body.connectionId).maybeSingle();
 if(error||!connection||connection.channel!=="whatsapp")return json({error:"WHATSAPP_CONNECTION_NOT_FOUND"},404);
 const tokenName=connection.credential_secret_name;const token=tokenName?Deno.env.get(tokenName):null;
 if(!token||!connection.external_account_id)return json({error:"WHATSAPP_SECRET_OR_PHONE_ID_MISSING"},422);
 const response=await fetch("https://graph.facebook.com/"+version+"/"+connection.external_account_id+"?fields=id,display_phone_number,verified_name",{
  headers:{"Authorization":"Bearer "+token},signal:AbortSignal.timeout(15000)
 });
 const result=await response.json().catch(()=>({}));
 if(!response.ok){await db.from("channel_connections").update({status:"error",updated_at:new Date().toISOString()}).eq("tenant_id",body.tenantId).eq("id",body.connectionId);return json({error:"META_CONNECTION_VERIFICATION_FAILED",providerStatus:response.status},422);}
 const{error:updateError}=await db.from("channel_connections").update({status:"active",updated_at:new Date().toISOString()}).eq("tenant_id",body.tenantId).eq("id",body.connectionId);
 if(updateError)return json({error:"CONNECTION_STATUS_UPDATE_FAILED"},422);
 return json({verified:true,displayPhoneNumber:result.display_phone_number??null,verifiedName:result.verified_name??null},200);
});
const corsHeaders={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"};
function json(body:unknown,status=200){return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store",...corsHeaders}});}
