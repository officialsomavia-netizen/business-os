import{describe,expect,it}from"vitest";import{createBookingSchema,normalizeDateRange}from"../lib/domain/booking";
describe("booking input boundary",()=>{const valid={tenantId:"10000000-0000-0000-0000-000000000001",customerId:"40000000-0000-0000-0000-000000000001",serviceId:"20000000-0000-0000-0000-000000000001",staffId:"30000000-0000-0000-0000-000000000001",startsAt:"2027-01-10T12:00:00+00:00"};
it("accepts valid input",()=>expect(createBookingSchema.safeParse(valid).success).toBe(true));
it("rejects malformed tenant IDs",()=>expect(createBookingSchema.safeParse({...valid,tenantId:"bad"}).success).toBe(false));
it("rejects client-supplied end time and price",()=>expect(createBookingSchema.safeParse({...valid,endsAt:"2027-01-10T13:00:00Z",price:1}).success).toBe(false));
it("bounds protein duration",()=>expect(createBookingSchema.safeParse({...valid,proteinDurationMinutes:60}).success).toBe(false));
it("rejects inverted date ranges",()=>expect(()=>normalizeDateRange("2027-01-02","2027-01-01")).toThrow("INVALID_DATE_RANGE"));
});