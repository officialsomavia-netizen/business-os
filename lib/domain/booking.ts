import { z } from "zod";
export const createBookingSchema = z.object({
 tenantId:z.string().uuid(),customerId:z.string().uuid(),serviceId:z.string().uuid(),staffId:z.string().uuid(),
 startsAt:z.string().datetime({offset:true}),proteinDurationMinutes:z.number().int().min(120).max(240).optional(),
 priceQuote:z.number().nonnegative().optional(),customerNote:z.string().trim().max(1000).optional()
}).strict();
export type CreateBookingInput=z.infer<typeof createBookingSchema>;
export function normalizeDateRange(from:string|null,to:string|null){
 const start=from?new Date(from):new Date(); const end=to?new Date(to):new Date(start.getTime()+7*86400000);
 if(!Number.isFinite(start.getTime())||!Number.isFinite(end.getTime())||end<=start) throw new Error("INVALID_DATE_RANGE");
 if(end.getTime()-start.getTime()>31*86400000) throw new Error("DATE_RANGE_TOO_LARGE");
 return {start:start.toISOString(),end:end.toISOString()};
}