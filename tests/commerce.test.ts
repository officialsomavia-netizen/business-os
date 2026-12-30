import{describe,expect,it}from"vitest";import{customerSchema,serviceSchema}from"../lib/domain/entities";import{expenseSchema,productSchema,saleSchema,stockMovementSchema}from"../lib/domain/commerce";
const tenantId="10000000-0000-0000-0000-000000000001";
describe("customer and service validation",()=>{
 it("accepts an E.164 Morocco phone",()=>expect(customerSchema.safeParse({tenantId,fullName:"Client",phoneE164:"+212612345678"}).success).toBe(true));
 it("rejects malformed phone",()=>expect(customerSchema.safeParse({tenantId,fullName:"Client",phoneE164:"0612345678"}).success).toBe(false));
 it("rejects protein durations outside 2-4 hours",()=>expect(serviceSchema.safeParse({tenantId,name:"Protein",priceAmount:1000,priceType:"starting_at",durationMinutes:60,isProtein:true}).success).toBe(false));
});
describe("inventory and finance validation",()=>{
 it("rejects negative product prices",()=>expect(productSchema.safeParse({tenantId,name:"Shampoo",costPrice:-1,salePrice:20}).success).toBe(false));
 it("rejects zero stock movement",()=>expect(stockMovementSchema.safeParse({tenantId,productId:"60000000-0000-0000-0000-000000000001",movementType:"purchase",quantityDelta:0}).success).toBe(false));
 it("rejects empty sales",()=>expect(saleSchema.safeParse({tenantId,paymentMethod:"cash",items:[]}).success).toBe(false));
 it("rejects non-positive expenses",()=>expect(expenseSchema.safeParse({tenantId,category:"rent",description:"Rent",amount:0,paymentMethod:"cash"}).success).toBe(false));
});