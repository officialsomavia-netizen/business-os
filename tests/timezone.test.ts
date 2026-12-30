import{describe,expect,it}from"vitest";import{zonedDayRange,zonedDateString}from"../lib/timezone";
describe("tenant timezone boundaries",()=>{
 it("uses the tenant's local calendar date",()=>{const now=new Date("2026-12-30T12:00:00.000Z");expect(zonedDateString(now,"Africa/Casablanca")).toBe("2026-12-30");const range=zonedDayRange(now,"Africa/Casablanca");expect(range.start).toBe("2026-12-29T23:00:00.000Z");expect(range.end).toBe("2026-12-30T23:00:00.000Z");});
 it("handles a daylight-saving 23-hour day",()=>{const now=new Date("2026-03-08T16:00:00.000Z");const range=zonedDayRange(now,"America/New_York");expect(new Date(range.end).getTime()-new Date(range.start).getTime()).toBe(23*60*60*1000);});
});