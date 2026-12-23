import { assertAlmostEquals, assertEquals } from "jsr:@std/assert@1";
import { doubtfulEnglish, sureness, urduIsBetter } from "./language_check.ts";

const seg = (avg_logprob: number, length = 2, compression_ratio = 1.2) => ({
  start: 0, end: length, avg_logprob, compression_ratio, text: "x",
});

Deno.test("sureness weighs long pieces more", () => {
  assertAlmostEquals(sureness([seg(-0.2, 9), seg(-1.2, 1)])!, -0.3);
  assertEquals(sureness([]), null);
  assertEquals(sureness([{ text: "x" }]), null);
});

Deno.test("only unsure English gets a second try", () => {
  assertEquals(doubtfulEnglish("English", [seg(-0.7)]), true);
  assertEquals(doubtfulEnglish("english", [seg(-0.15)]), false);
  assertEquals(doubtfulEnglish("arabic", [seg(-0.7)]), false);
  assertEquals(doubtfulEnglish("english", []), false);
  assertEquals(doubtfulEnglish(undefined, [seg(-0.7)]), false);
});

Deno.test("the surer reading wins, but not the same words on repeat", () => {
  assertEquals(urduIsBetter([seg(-0.7)], [seg(-0.4)]), true);
  assertEquals(urduIsBetter([seg(-0.4)], [seg(-0.7)]), false);
  assertEquals(urduIsBetter([seg(-0.7)], [seg(-0.1, 2, 6)]), false);
  assertEquals(urduIsBetter([seg(-0.7)], []), false);
});
