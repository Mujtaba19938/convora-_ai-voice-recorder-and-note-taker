import { assertEquals } from "jsr:@std/assert@1";
import { cleanTranscript, isSoundLabel } from "./transcript_clean.ts";

const seg = (start: number, text: string) => ({ start, end: start + 2, text });

Deno.test("sound labels in any language", () => {
  for (const t of ["موسیقی", "[Music]", "(music)", "♪", "♪♪♪", "Music.", "موسيقى", "संगीत", " "]) {
    assertEquals(isSoundLabel(t), true, t);
  }
  for (const t of ["Music is my life", "زندگی جنت ہو جاتی", "music video tonight"]) {
    assertEquals(isSoundLabel(t), false, t);
  }
});

Deno.test("the phone-audio sample: drops the made-up 'music'", () => {
  const r = cleanTranscript("اگر اتنے آسوش کے خدا میں باہر دے موسیقی", [
    seg(0, "اگر اتنے آسوش کے خدا میں باہر دے"),
    seg(30, "موسیقی"),
  ]);
  assertEquals(r.segments.map((s) => s.text), ["اگر اتنے آسوش کے خدا میں باہر دے"]);
  assertEquals(r.text, "اگر اتنے آسوش کے خدا میں باہر دے");
});

Deno.test("a line said twice stays; a third time and on goes", () => {
  const r = cleanTranscript("x", [
    seg(0, "زندگی جنت ہو جاتی"),
    seg(2, "زندگی جنت ہو جاتی"),
    seg(4, "زندگی جنت ہو جاتی۔"),
    seg(6, "Thank you."),
    seg(8, "Thank you."),
    seg(10, "Thank you."),
    seg(12, "Thank you."),
    seg(14, "Bye"),
  ]);
  assertEquals(r.segments.map((s) => s.start), [0, 2, 6, 8, 14]);
});

Deno.test("nothing to drop keeps Whisper's own text", () => {
  const segments = [seg(0, "Hello"), seg(2, "there")];
  assertEquals(cleanTranscript(" Hello, there ", segments), { text: "Hello, there", segments });
});

Deno.test("only music gives an empty transcript", () => {
  assertEquals(cleanTranscript("[Music]", []).text, "");
  assertEquals(cleanTranscript("موسیقی", [seg(0, "موسیقی")]).text, "");
});
