/// <reference lib="deno.ns" />
import{createClient}from"https://esm.sh/@supabase/supabase-js@2.49.1";
Deno.serve(async(request)=>{
 if(request.method!=="POST")return json({error:"METHOD_NOT_ALLOWED"},405);
 const secret=Deno.env.get("INTERNAL_WORKER_SECRET");if(!secret||request.headers.get("x-internal-worker-secret")!==secret)return json({error:"UNAUTHORIZED"},401);
 const url=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),version=Deno.env.get("META_GRAPH_API_VERSION");
 if(!url||!key)return json({error:"SUPABASE_CONFIGURATION_MISSING"},503);
 const db=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const{data:jobs,error}=await db.rpc("claim_outbound_message_jobs",{p_limit:20});
 if(error)return json({error:"OUTBOX_CLAIM_FAILED"},500);
 let sent=0,failed=0;
 for(const job of jobs??[]){
  try{
   const{data:message,error:messageError}=await db.from("messages").select("id,tenant_id,body,content_type,conversation_id,conversations(channel,customer_id,channel_connection_id,customers(phone_e164),channel_connections(channel,external_account_id,credential_secret_name,status))").eq("tenant_id",job.tenant_id).eq("id",job.message_id).single();
   if(messageError||!message)throw new Error("MESSAGE_NOT_FOUND");
   const conversation=Array.isArray(message.conversations)?message.conversations[0]:message.conversations;
   const connection=Array.isArray(conversation?.channel_connections)?conversation.channel_connections[0]:conversation?.channel_connections;
   const customer=Array.isArray(conversation?.customers)?conversation.customers[0]:conversation?.customers;
   if(conversation?.channel!=="whatsapp"||connection?.channel!=="whatsapp"||connection.status!=="active")throw new Error("CHANNEL_NOT_READY");
   const tokenName=connection.credential_secret_name;
   const accessToken=tokenName?Deno.env.get(tokenName):null;
   const graphVersion=version;
   const phoneNumberId=connection.external_account_id;
   if(!accessToken||!graphVersion||!phoneNumberId||!customer?.phone_e164)throw new Error("WHATSAPP_CONFIGURATION_INCOMPLETE");
   if(message.content_type!=="text"||!message.body)throw new Error("UNSUPPORTED_MESSAGE_CONTENT");
   const{data:lastInbound}=await db.from("messages").select("created_at").eq("tenant_id",job.tenant_id).eq("conversation_id",message.conversation_id).eq("direction","inbound").order("created_at",{ascending:false}).limit(1).maybeSingle();
   const withinWindow=lastInbound&&Date.now()-new Date(lastInbound.created_at).getTime()<24*60*60*1000;
   let sendPayload:Record<string,unknown>;
   if(withinWindow){sendPayload={messaging_product:"whatsapp",recipient_type:"individual",to:String(customer.phone_e164).replace(/^\\+/,""),type:"text",text:{preview_url:false,body:message.body}};}
   else{
    const templateName=Deno.env.get("WHATSAPP_OUTBOUND_TEMPLATE_NAME"),language=Deno.env.get("WHATSAPP_TEMPLATE_LANGUAGE");
    if(!templateName||!language)throw new Error("WHATSAPP_TEMPLATE_REQUIRED_OUTSIDE_24H");
    sendPayload={messaging_product:"whatsapp",recipient_type:"individual",to:String(customer.phone_e164).replace(/^\\+/,""),type:"template",template:{name:templateName,language:{code:language},components:[{type:"body",parameters:[{type:"text",text:String(message.body).slice(0,1024)}]}]}};
   }
   const response=await fetch("https://graph.facebook.com/"+graphVersion+"/"+phoneNumberId+"/messages",{
    method:"POST",headers:{"Authorization":"Bearer "+accessToken,"Content-Type":"application/json"},
    body:JSON.stringify(sendPayload),signal:AbortSignal.timeout(20000)
   });
   const result=await response.json().catch(()=>({}));
   if(!response.ok)throw new Error("WHATSAPP_HTTP_"+response.status);
   const providerId=result.messages?.[0]?.id;
   await db.rpc("complete_outbound_message_job",{p_job_id:job.id,p_provider_message_id:providerId??null});
   sent++;
  }catch(error){
   await db.rpc("fail_outbound_message_job",{p_job_id:job.id,p_error:String(error).slice(0,1000)});
   failed++;
  }
 }
 return json({claimed:jobs?.length??0,sent,failed},200);
});
function json(body:unknown,status=200){return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});}
