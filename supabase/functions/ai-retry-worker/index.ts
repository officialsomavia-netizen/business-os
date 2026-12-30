/// <reference lib="deno.ns" />\nimport{createClient}from"https://esm.sh/@supabase/supabase-js@2.49.1";
Deno.serve(async(request)=>{
 if(request.method!=="POST")return json({error:"METHOD_NOT_ALLOWED"},405);
 const secret=Deno.env.get("INTERNAL_WORKER_SECRET");if(!secret||request.headers.get("x-internal-worker-secret")!==secret)return json({error:"UNAUTHORIZED"},401);
 const url=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");if(!url||!key)return json({error:"SUPABASE_CONFIGURATION_MISSING"},503);
 const db=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const{data:runs,error}=await db.rpc("claim_ai_conversation_runs",{p_limit:20});if(error)return json({error:"AI_RETRY_CLAIM_FAILED"},500);
 let retried=0,completed=0,failed=0,skipped=0;
 for(const run of runs??[]){
  try{
   const{data:conversation}=await db.from("conversations").select("id,state,human_takeover").eq("tenant_id",run.tenant_id).eq("id",run.conversation_id).maybeSingle();
   if(!conversation||conversation.human_takeover||["resolved","archived"].includes(conversation.state)){
    await db.from("ai_conversation_runs").update({status:"completed",finished_at:new Date().toISOString(),locked_at:null,last_error:null}).eq("id",run.id);skipped++;continue;
   }
   const response=await fetch(url+"/functions/v1/ai-receptionist",{method:"POST",headers:{"Authorization":"Bearer "+key,"apikey":key,"Content-Type":"application/json","x-internal-worker-secret":secret},body:JSON.stringify({tenantId:run.tenant_id,conversationId:run.conversation_id,retryRunId:run.id})});
   if(!response.ok){await db.from("ai_conversation_runs").update({status:"failed",finished_at:new Date().toISOString(),locked_at:null,last_error:"AI retry HTTP "+response.status}).eq("id",run.id);failed++;continue;}
   retried++;completed++;
  }catch(error){await db.from("ai_conversation_runs").update({status:"failed",finished_at:new Date().toISOString(),locked_at:null,last_error:String(error).slice(0,1000)}).eq("id",run.id);failed++;}
 }
 return json({claimed:runs?.length??0,retried,completed,failed,skipped},200);
});
function json(body:unknown,status=200){return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});}
