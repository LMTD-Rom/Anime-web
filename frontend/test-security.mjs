import assert from "node:assert/strict";
import { isSafeEmbedUrl, isSafeLocalPath, safeLocalPath } from "./src/lib/security.ts";

const tests = [];
function test(name, fn) {
    tests.push([name, fn]);
}

test("keeps a normal local path", () => {
    assert.equal(safeLocalPath("/watch/episode-1"), "/watch/episode-1");
});

test("rejects absolute and protocol-relative URLs", () => {
    assert.equal(safeLocalPath("https://evil.example/steal"), "/");
    assert.equal(safeLocalPath("//evil.example/steal"), "/");
});

test("rejects backslashes and encoded separators", () => {
    assert.equal(safeLocalPath("/\\\\evil.example/steal"), "/");
    assert.equal(safeLocalPath("/%2f%2fevil.example/steal"), "/");
    assert.equal(safeLocalPath("/%2F%2Fevil.example/steal"), "/");
    assert.equal(safeLocalPath("/%5c%5cevil.example"), "/");
    assert.equal(safeLocalPath("\\evil.example"), "/");
});

test("rejects values that do not start with a slash", () => {
    assert.equal(isSafeLocalPath("watch/episode-1"), false);
    assert.equal(isSafeLocalPath(null), false);
    assert.equal(isSafeLocalPath(""), false);
});

test("keeps same-origin dot segments local", () => {
    const value = safeLocalPath("/%2e%2e/");
    assert.equal(value.startsWith("/"), true);
    assert.equal(value.includes("evil.example"), false);
});

test("accepts http and https embed URLs", () => {
    assert.equal(isSafeEmbedUrl("https://video.example/embed"), true);
    assert.equal(isSafeEmbedUrl("http://video.example/embed"), true);
});

test("rejects dangerous or malformed embed URLs", () => {
    assert.equal(isSafeEmbedUrl("javascript:alert(1)"), false);
    assert.equal(isSafeEmbedUrl("data:text/html,<script>alert(1)</script>"), false);
    assert.equal(isSafeEmbedUrl("//evil.example/embed"), false);
    assert.equal(isSafeEmbedUrl("not a url"), false);
    assert.equal(isSafeEmbedUrl(""), false);
    assert.equal(isSafeEmbedUrl(null), false);
});

for (const [name, fn] of tests) {
    try {
        fn();
    } catch (error) {
        console.error(`FAIL: ${name}`);
        throw error;
    }
}

console.log(`security helper tests: ${tests.length} passed`);
