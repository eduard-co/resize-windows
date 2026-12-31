// Checks that the landing page still matches the app. GitHub runs this before it publishes the page,
// so a page with old sizes or missing pictures never goes online.
//
// Run it yourself with: node --test "website/"*.mjs

import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { test } from "node:test";

/// Reads a file. The path starts at the main folder of the project, one above this file's.
const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), "utf8");

const page = read("website/site/index.html");

test("the sizes are the same as in the app", () => {
    // Only lines that hold nothing but a size, because the comments mention sizes too.
    const swift = read("Resize Windows/Windows/Resolution.swift");
    const inApp = [...swift.matchAll(/^ *Resolution\((\d+), (\d+)\),$/gm)];

    // On the page they look like this: [640, 480]
    const onPage = [...read("website/site/script.js").matchAll(/\[(\d+), (\d+)\]/g)];

    // "slice" leaves out the size that the page previews first, which is at the end of the file.
    const plain = (matches) => matches.map((match) => `${match[1]} × ${match[2]}`);
    assert.ok(inApp.length > 0);
    assert.deepEqual(plain(onPage).slice(0, inApp.length), plain(inApp));
});

test("the page names the oldest macOS that the app runs on", () => {
    const project = read("Resize Windows.xcodeproj/project.xcproj");
    const targets = [...project.matchAll(/"MACOSX_DEPLOYMENT_TARGET": "(\d+)/g)];
    const oldest = Math.max(...targets.map((match) => Number(match[1])));
    assert.ok(page.includes(`<strong>macOS ${oldest}</strong>`), `expected macOS ${oldest}`);
});

test("every picture and link on the page exists", () => {
    // Only the page's own files. Addresses that start with "https" are other websites.
    for (const [, path] of page.matchAll(/(?:src|srcset|href)="(?!https|#)([^"]+)"/g)) {
        assert.ok(existsSync(new URL(`site/${path}`, import.meta.url)), `${path} is missing`);
    }

    // Links that start with "#" jump to a place on the page itself.
    for (const [, id] of page.matchAll(/href="#([^"]+)"/g)) {
        assert.ok(page.includes(`id="${id}"`), `there is no place called ${id}`);
    }

    // The scripts name these in pieces, and the shared link shows the last one.
    for (const name of ["debug-main-ro-light", "debug-main-ro-dark", "share"]) {
        assert.ok(existsSync(new URL(`site/images/${name}.png`, import.meta.url)), `${name} is missing`);
    }
});

test("no two places on the page have the same name", () => {
    const names = [...page.matchAll(/\sid="([^"]+)"/g)].map((match) => match[1]);
    assert.deepEqual(names, [...new Set(names)]);
});
