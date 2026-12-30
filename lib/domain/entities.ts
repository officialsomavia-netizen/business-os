import { z } from "zod";
export const customerSchema = z.object({
 tenantId:z.string().uuid(), fullName:z.string().trim().min(1).max(160),
 phoneE164:z.string().trim().max(20).regex(/^\+[1-9]\d{7,14}$/).optional().or(z.literal("")),
 email:z.string().email().max(254).optional().or(z.literal("")),
 notes:z.string().max(2000).optional(), marketingConsent:z.boolean().default(false)
}).strict();
export const serviceSchema = z.object({
 tenantId:z.string().uuid(), name:z.string().trim().min(1).max(120),
 description:z.string().max(1000).optional(), priceAmount:z.number().nonnegative().max(10000000),
 priceType:z.enum(["fixed","starting_at","quote"]), durationMinutes:z.number().int().min(5).max(720),
 isProtein:z.boolean().default(false)
}).strict().superRefine((v,ctx)=>{
 if(v.isProtein&&(v.durationMinutes<120||v.durationMinutes>240))
  ctx.addIssue({code:"custom",message:"Protein duration must be 120-240 minutes",path:["durationMinutes"]});
});
export const staffSchema=z.object({tenantId:z.string().uuid(),displayName:z.string().trim().min(1).max(120)}).strict();
