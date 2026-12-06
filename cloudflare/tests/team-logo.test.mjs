import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {teamLogo} from '../public/team-logo.mjs';

test('each NBA team has a local PNG and unknown IDs leave the team name on its own',()=>{
  for(let id=1;id<=30;id++) {
    assert.ok(teamLogo(String(id)).includes(`src="/team-logos/${id}.png"`));
    const image=readFileSync(new URL(`../public/team-logos/${id}.png`,import.meta.url));
    assert.equal(image.subarray(0,8).toString('hex'),'89504e470d0a1a0a');
    assert.equal(image.readUInt32BE(16),96);
    assert.equal(image.readUInt32BE(20),96);
  }
  for(const id of [null,'','31','../1','1"']) assert.equal(teamLogo(id),'');
});
