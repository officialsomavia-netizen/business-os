/// <reference lib="deno.ns" />\nimport{createClient}from"https://esm.sh/@supabase/supabase-js@2.49.1";
Deno.serve(async(request)=>{
 if(request.method!=="POST")return json({error:"METHOD_NOT_ALLOWED"},405);
 const secret=Deno.env.get("INTERNAL_WORKER_SECRET");if(!secret||request.headers.get("x-internal-worker-secret")!==secret)return json({error:"UNAUTHORIZED"},401);
 const url=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),version=Deno.env.get("META_GRAPH_API_VERSION"),templateName=Deno.env.get("WHATSAPP_REMINDER_TEMPLATE_NAME"),language=Deno.env.get("WHATSAPP_TEMPLATE_LANGUAGE");
 if(!url||!key)return json({error:"SUPABASE_CONFIGURATION_MISSING"},503);
 const db=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
 const{data:jobs,error}=await db.rpc("claim_due_reminder_jobs",{p_limit:50});
 if(error)return json({error:"REMINDER_CLAIM_FAILED"},500);
 let sent=0,failed=0,cancelled=0;
 for(const job of jobs??[]){
  try{
   const{data:appointment,error:appointmentError}=await db.from("appointments").select("id,status,starts_at,tenant_id,customers(full_name,phone_e164),services(name),tenants(name,timezone)").eq("tenant_id",job.tenant_id).eq("id",job.appointment_id).single();
   if(appointmentError||!appointment)throw new Error("APPOINTMENT_NOT_FOUND");
   if(!["pending","confirmed"].includes(appointment.status)){
    await db.rpc("cancel_claimed_reminder_job",{p_job_id:job.id});cancelled++;continue;
   }
   const{data:connection,error:connectionError}=await db.from("channel_connections").select("id,channel,external_account_id,credential_secret_name,status").eq("tenant_id",job.tenant_id).eq("channel","whatsapp").eq("status","active").limit(1).maybeSingle();
   if(connectionError)throw connectionError;
   const customer=Array.isArray(appointment.customers)?appointment.customers[0]:appointment.customers;
   const service=Array.isArray(appointment.services)?appointment.services[0]:appointment.services;
   const tenant=Array.isArray(appointment.tenants)?appointment.tenants[0]:appointment.tenants;
   const tokenName=connection?.credential_secret_name;const token=tokenName?Deno.env.get(tokenName):null;
   if(!connection||!token||!version||!connection.external_account_id||!customer?.phone_e164)throw new Error("WHATSAPP_REMINDER_CONFIGURATION_INCOMPLETE");
   const zone=tenant?.timezone??"Africa/Casablanca";
   const dateText=new Intl.DateTimeFormat("fr-MA",{timeZone:zone,weekday:"long",day:"numeric",month:"long"}).format(new Date(appointment.starts_at));
   const timeText=new Intl.DateTimeFormat("fr-MA",{timeZone:zone,hour:"2-digit",minute:"2-digit"}).format(new Date(appointment.starts_at));
   const business=tenant?.name??"votre établissement";
   const serviceName=service?.name??"votre rendez-vous";
   if(!templateName||!language)throw new Error("WHATSAPP_REMINDER_TEMPLATE_NOT_CONFIGURED");
   const response=await fetch("https://graph.facebook.com/"+version+"/"+connection.external_account_id+"/messages",{
    method:"POST",headers:{"Authorization":"Bearer "+token,"Content-Type":"application/json"},
    body:JSON.stringify({messaging_product:"whatsapp",recipient_type:"individual",to:String(customer.phone_e164).replace(/^\\+/,""),type:"template",template:{name:templateName,language:{code:language},components:[{type:"body",parameters:[{type:"text",text:String(business).slice(0,80)},{type:"text",text:String(serviceName).slice(0,80)},{type:"text",text:dateText},{type:"text",text:timeText}]}]}}),
    signal:AbortSignal.timeout(20000)
   });
   if(!response.ok)throw new Error("WHATSAPP_HTTP_"+response.status);
   await db.rpc("complete_reminder_job",{p_job_id:job.id});sent++;
  }catch(error){await db.rpc("fail_reminder_job",{p_job_id:job.id,p_error:String(error).slice(0,1000)});failed++;}
 }
 return json({claimed:jobs?.length??0,sent,failed,cancelled},200);
});
function json(body:unknown,status=200){return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});}
