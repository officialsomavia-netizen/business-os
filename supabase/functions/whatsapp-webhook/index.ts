/// <reference lib="deno.ns" />\nimport{createClient}from"https://esm.sh/@supabase/supabase-js@2.49.1";
const encoder=new TextEncoder();
Deno.serve(async(request)=>{
 if(request.method==="GET"){
  const url=new URL(request.url);const mode=url.searchParams.get("hub.mode");const token=url.searchParams.get("hub.verify_token");const challenge=url.searchParams.get("hub.challenge");
  const expected=Deno.env.get("WHATSAPP_VERIFY_TOKEN");
  if(mode==="subscribe"&&expected&&token===expected&&challenge)return new Response(challenge,{status:200});
  return new Response("Forbidden",{status:403});
 }
 if(request.method!=="POST")return json({error:"METHOD_NOT_ALLOWED"},405);
 const appSecret=Deno.env.get("META_APP_SECRET");const signature=request.headers.get("x-hub-signature-256");
 if(!appSecret||!signature)return json({error:"SIGNATURE_CONFIGURATION_MISSING"},503);
 const raw=await request.text();if(!await verifySignature(raw,signature,appSecret))return json({error:"INVALID_SIGNATURE"},401);
 const url=Deno.env.get("SUPABASE_URL"),serviceKey=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),workerSecret=Deno.env.get("INTERNAL_WORKER_SECRET");
 if(!url||!serviceKey||!workerSecret)return json({error:"SERVER_CONFIGURATION_MISSING"},503);
 const db=createClient(url,serviceKey,{auth:{persistSession:false,autoRefreshToken:false}});
 const payload=JSON.parse(raw);let ingested=0,duplicates=0,statusUpdates=0,unmatched=0;
 try{
  for(const entry of payload.entry??[])for(const change of entry.changes??[]){
   if(change.field!=="messages")continue;const value=change.value??{};const phoneNumberId=value.metadata?.phone_number_id;if(!phoneNumberId)continue;
   const{data:connection,error:connectionError}=await db.from("channel_connections").select("id,tenant_id").eq("channel","whatsapp").eq("external_account_id",phoneNumberId).eq("status","active").maybeSingle();
   if(connectionError)throw connectionError;if(!connection){unmatched++;continue;}
   const hash=await sha256(raw);
   for(const message of value.messages??[]){
    const from=String(message.from??"");const providerId=String(message.id??"");if(!from||!providerId)continue;
    const profile=(value.contacts??[]).find((c:any)=>String(c.wa_id)===from)?.profile?.name??null;
    const type=String(message.type??"text");const contentType=["text","image","audio","video","document"].includes(type)?type:"event";
    const body=type==="text"?String(message.text?.body??""):String(message[type]?.caption??(type==="image"?"توصلنا بصورة.":type==="audio"?"توصلنا برسالة صوتية.":type==="video"?"توصلنا بفيديو.":type==="document"?"توصلنا بملف.":"توصلنا برسالة."));
    const receivedAt=message.timestamp?new Date(Number(message.timestamp)*1000).toISOString():new Date().toISOString();
    const{data:result,error}=await db.rpc("ingest_whatsapp_message",{
     p_tenant_id:connection.tenant_id,p_channel_connection_id:connection.id,p_provider_message_id:providerId,
     p_sender_phone_e164:"+"+from,p_sender_name:profile,p_body:body,p_content_type:contentType,p_payload_hash:hash,p_received_at:receivedAt
    });
    if(error)throw error;const record=Array.isArray(result)?result[0]:result;
    if(record?.was_duplicate){duplicates++;continue;}
    if(record?.conversation_id){
     ingested++;
     const ai=await fetch(url+"/functions/v1/ai-receptionist",{method:"POST",headers:{"Authorization":"Bearer "+serviceKey,"apikey":serviceKey,"Content-Type":"application/json","x-internal-worker-secret":workerSecret},body:JSON.stringify({tenantId:connection.tenant_id,conversationId:record.conversation_id})});
     if(!ai.ok){
      await db.from("ai_conversation_runs").upsert({
       tenant_id:connection.tenant_id,conversation_id:record.conversation_id,inbound_message_id:record.message_id,
       status:"failed",attempts:0,locked_at:null,finished_at:new Date().toISOString(),last_error:"AI dispatch HTTP "+ai.status
      },{onConflict:"tenant_id,inbound_message_id"});
     }
    }
   }
   for(const status of value.statuses??[]){
    const state=String(status.status??"");const providerId=String(status.id??"");if(!providerId)continue;
    const{data:updated,error}=await db.rpc("update_message_delivery_status",{p_tenant_id:connection.tenant_id,p_provider_message_id:providerId,p_status:state});
    if(error)throw error;if(updated)statusUpdates++;
   }
  }
  return json({received:ingested,duplicates,statusUpdates,unmatched},200);
 }catch(error){return json({error:"WEBHOOK_PROCESSING_FAILED",detail:String(error).slice(0,250)},500);}
});
async function verifySignature(raw:string,provided:string,secret:string){const key=await crypto.subtle.importKey("raw",encoder.encode(secret),{name:"HMAC",hash:"SHA-256"},false,["sign"]);const signed=await crypto.subtle.sign("HMAC",key,encoder.encode(raw));const expected="sha256="+Array.from(new Uint8Array(signed)).map(x=>x.toString(16).padStart(2,"0")).join("");return constantTimeEqual(expected,provided);}
function constantTimeEqual(a:string,b:string){if(a.length!==b.length)return false;let diff=0;for(let i=0;i<a.length;i++)diff|=a.charCodeAt(i)^b.charCodeAt(i);return diff===0;}
async function sha256(value:string){const hash=await crypto.subtle.digest("SHA-256",encoder.encode(value));return Array.from(new Uint8Array(hash)).map(x=>x.toString(16).padStart(2,"0")).join("");}
function json(body:unknown,status=200){return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});}
