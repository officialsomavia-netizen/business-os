import {NextRequest,NextResponse} from "next/server";import {createSupabaseServerClient} from "@/lib/supabase/server";import {createBookingSchema,normalizeDateRange} from "@/lib/domain/booking";
export const dynamic="force-dynamic";
export async function GET(request:NextRequest){
 try{const supabase=await createSupabaseServerClient();const{data:{user}}=await supabase.auth.getUser();if(!user)return NextResponse.json({error:"UNAUTHENTICATED"},{status:401});
 const tenantId=request.nextUrl.searchParams.get("tenantId");if(!tenantId)return NextResponse.json({error:"TENANT_REQUIRED"},{status:400});
 const range=normalizeDateRange(request.nextUrl.searchParams.get("from"),request.nextUrl.searchParams.get("to"));
 const{data,error}=await supabase.from("appointments").select("id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount,customer_note,customers(full_name,phone_e164),services(name),staff(display_name)").eq("tenant_id",tenantId).gte("starts_at",range.start).lt("starts_at",range.end).order("starts_at").limit(250);
 if(error)throw error;return NextResponse.json({data},{headers:{"Cache-Control":"private,no-store"}});
 }catch(error){return NextResponse.json({error:error instanceof Error?error.message:"REQUEST_FAILED"},{status:400});}
}
export async function POST(request:NextRequest){
 try{const supabase=await createSupabaseServerClient();const{data:{user}}=await supabase.auth.getUser();if(!user)return NextResponse.json({error:"UNAUTHENTICATED"},{status:401});
 const parsed=createBookingSchema.safeParse(await request.json());if(!parsed.success)return NextResponse.json({error:"INVALID_BOOKING_INPUT",details:parsed.error.flatten()},{status:400});const v=parsed.data;
 const{data,error}=await supabase.rpc("create_booking",{p_tenant_id:v.tenantId,p_customer_id:v.customerId,p_service_id:v.serviceId,p_staff_id:v.staffId,p_starts_at:v.startsAt,p_protein_duration_minutes:v.proteinDurationMinutes??null,p_price_quote:v.priceQuote??null,p_customer_note:v.customerNote??null});
 if(error)return NextResponse.json({error:error.message},{status:422});return NextResponse.json({id:data},{status:201,headers:{"Cache-Control":"no-store"}});
 }catch(error){return NextResponse.json({error:error instanceof Error?error.message:"REQUEST_FAILED"},{status:400});}
}