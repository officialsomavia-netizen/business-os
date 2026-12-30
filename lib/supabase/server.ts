import { createServerClient } from "@supabase/ssr";
import { cookies } from "next/headers";
type CookieOptions = Parameters<Awaited<ReturnType<typeof cookies>>["set"]>[2];
type CookieToSet = { name: string; value: string; options?: CookieOptions };
export async function createSupabaseServerClient() {
 const cookieStore=await cookies(); const url=process.env.NEXT_PUBLIC_SUPABASE_URL; const key=process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY;
 if(!url||!key) throw new Error("SUPABASE_ENV_NOT_CONFIGURED");
 return createServerClient(url,key,{cookies:{
  getAll(){return cookieStore.getAll();},
  setAll(values:CookieToSet[]){try{values.forEach(({name,value,options})=>cookieStore.set(name,value,options));}catch{/* Middleware refreshes cookies. */}}
 }});
}