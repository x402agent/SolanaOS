import test from "node:test";
import assert from "node:assert/strict";
import { assessAdmission, certifiedCatalog } from "./lean-admission.mjs";

test("unverified candidates are excluded", () => {
  const result = certifiedCatalog([{id:"skill",proof:"not_checked"}]);
  assert.equal(result.candidateCount,1);
  assert.equal(result.certifiedCount,0);
  assert.deepEqual(result.items,[]);
});
test("self-reported proof and anchor never admit", () => {
  const fake = {proof:"verified",attestation:"finalized",admitted:true,
    signature:"fake",bundleHash:"sha256-"+"a".repeat(64)};
  assert.equal(assessAdmission(fake).admitted,false);
  assert.deepEqual(certifiedCatalog([fake,null,{},undefined]).items,[]);
});
test("invalid catalog input fails rather than certifies", () => {
  assert.throws(()=>certifiedCatalog(null),TypeError);
  assert.throws(()=>certifiedCatalog({items:[]}),TypeError);
  assert.equal(certifiedCatalog([]).authorizesExecution,false);
});
