// Run against a disposable browser profile; never sign in or write team data.
const {chromium} = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const target = process.env.AST_TEST_URL || 'http://127.0.0.1:4174/AST/ast-web/';
const out = path.resolve(__dirname, '../verification');
fs.mkdirSync(out, {recursive:true});
(async () => {
  const browser = await chromium.launch({channel:'msedge', headless:true});
  try {
    for (const width of [390,1000]) {
      const page = await browser.newPage({viewport:{width,height:900},locale:'ko-KR'});
      page.setDefaultTimeout(60000);
      const errors=[];
      page.on('pageerror', e=>errors.push(String(e)));
      await page.route('https://script.google.com/**', r=>r.abort());
      await page.addInitScript(() => {
        window.referenceProbe={starts:[],stops:[],down:0,contexts:0};
        addEventListener('pointerdown',()=>window.referenceProbe.down=performance.now(),true);
        const Native=window.AudioContext;
        window.AudioContext=class extends Native {
          constructor(...args) {
            super(...args); window.referenceProbe.contexts++;
            const create=this.createBufferSource.bind(this);
            this.createBufferSource=(...params)=>{
              const source=create(...params), start=source.start.bind(source), stop=source.stop.bind(source);
              source.start=(...args)=>{
                const pcm=source.buffer?.getChannelData(0);
                let peak=0;
                if(pcm) for(const sample of pcm) peak=Math.max(peak,Math.abs(sample));
                window.referenceProbe.starts.push({ms:performance.now()-window.referenceProbe.down,peak,
                  sample:pcm ? Array.from(pcm.slice(4096,8192)) : []});
                return start(...args);
              };
              source.stop=(...args)=>{window.referenceProbe.stops.push(performance.now());return stop(...args);};
              return source;
            };
          }
        };
      });
      await page.goto(target,{waitUntil:'networkidle'});
      console.log('Loaded',width);
      await page.locator('flutter-view').waitFor();
      if(await page.locator('flt-semantics-placeholder').count())
        await page.locator('flt-semantics-placeholder').evaluate(e=>e.click());
      await page.mouse.click(width/2,450); // AST's existing tap-to-enter splash.
      const click = async name => {
        console.log('Click',name);
        const button=page.getByRole('button',{name,exact:true});
        await button.waitFor();
        await page.waitForFunction(el=>el.getAttribute('aria-disabled')!=='true',await button.elementHandle(),{timeout:15000});
        await button.evaluate(e=>e.click());
        await page.evaluate(()=>Promise.race([
          new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))),
          new Promise(r=>setTimeout(r,200)),
        ]));
      };
      await click('NWC 플레이어 먼저 사용하기');
      await click('예제 악보 열기');
      const play=page.getByRole('button',{name:'전체 파트 재생',exact:true});
      await play.waitFor();
      const tone=page.getByRole('button',{name:/기준음 듣기/});
      for(let i=0;i<15;i++) {
        const b=await tone.boundingBox().catch(()=>null);
        const edge=await page.getByRole('button',{name:'아래 메뉴 더 보기',exact:true}).boundingBox();
        if(b && edge && b.y>=56 && b.y+b.height<=edge.y) break;
        await click('아래 메뉴 더 보기'); await page.waitForTimeout(200);
      }
      await tone.waitFor();
      await page.waitForFunction(el=>el.getAttribute('aria-disabled')!=='true',await tone.elementHandle(),{timeout:45000});
      await page.waitForTimeout(300);
      assert.equal(await page.evaluate(()=>window.referenceProbe.contexts),0,'Preparation does not claim audio');
      const box=await tone.boundingBox();
      assert(box);
      for(let i=0;i<5;i++) {
        const before=await page.evaluate(()=>window.referenceProbe.starts.length);
        await page.mouse.move(box.x+box.width/2,box.y+box.height/2);
        await page.mouse.down(); await page.waitForTimeout(60);
        const during=await page.evaluate(()=>window.referenceProbe.starts.length);
        await page.mouse.up(); await page.waitForTimeout(70);
        assert.equal(during,before+1,'60ms press starts piano');
        assert.equal(await page.evaluate(()=>window.referenceProbe.stops.length),before+1);
      }
      const original=await page.evaluate(()=>window.referenceProbe.starts.at(-1).sample);
      await click('반음 올리기'); await page.waitForTimeout(250);
      await page.waitForFunction(el=>el.getAttribute('aria-disabled')!=='true',await tone.elementHandle(),{timeout:15000});
      assert.deepEqual(await tone.boundingBox(),box,'Button stays fixed when pitch label changes');
      await page.mouse.down(); await page.waitForTimeout(60); await page.mouse.up();
      await page.waitForTimeout(100);
      assert.notDeepEqual(await page.evaluate(()=>window.referenceProbe.starts.at(-1).sample),original);
      await page.screenshot({path:path.join(out,`ast-nwc-${width}.png`)});
      const probe=await page.evaluate(()=>({contexts:window.referenceProbe.contexts,
        peaks:window.referenceProbe.starts.map(x=>x.peak),onsetMs:window.referenceProbe.starts.map(x=>x.ms)}));
      assert(probe.peaks.every(peak=>peak>=.14 && peak<=.18));
      // Actual HTML media playback, pause/resume, rapid stop/start and route exit.
      async function start() {
        await click('전체 파트 재생');
        await page.waitForFunction(()=>{const a=document.querySelector('#nwc-score-audio'); return a?.src.startsWith('blob:')&&!a.paused&&a.currentTime>0.05},null,{timeout:15000});
      }
      await start();
      assert.equal(await tone.getAttribute('aria-disabled'),'true','Reference audio excluded while playing');
      await click('일시정지');
      await page.waitForFunction(()=>document.querySelector('#nwc-score-audio').paused,null,{timeout:10000});
      const position=await page.evaluate(()=>document.querySelector('#nwc-score-audio').currentTime);
      await page.waitForTimeout(250);
      assert(Math.abs(await page.evaluate(()=>document.querySelector('#nwc-score-audio').currentTime)-position)<.05);
      await click('재개');
      await page.waitForFunction(p=>document.querySelector('#nwc-score-audio').currentTime>p+.15,position,{timeout:10000});
      await click('정지');
      for(let i=0;i<3;i++) { await start(); await click('정지'); }
      await page.waitForFunction(()=>!document.querySelector('#nwc-score-audio')?.hasAttribute('src'),null,{timeout:10000});
      if(width===1000) {
        // More than 64MiB as full WAV: must use the bounded incremental engine.
        const longScore='!NoteWorthyComposer(2.75)\n|AddStaff|Name:"Long test"\n|Clef|Type:Treble\n|TimeSig|Signature:4/4\n|Tempo|Tempo:100\n'+
          '|Note|Dur:Whole|Pos:0\n|Bar\n'.repeat(700)+'!NoteWorthyComposer-End\n';
        const chooser=page.waitForEvent('filechooser');
        await page.getByRole('button',{name:'파일 열기',exact:true}).evaluate(e=>e.click());
        await (await chooser).setFiles({name:'long.nwctxt',mimeType:'text/plain',buffer:Buffer.from(longScore)});
        await page.waitForTimeout(500); // Static canvas title is not a DOM text node.
        await click('전체 파트 재생');
        const pause=page.getByRole('button',{name:'일시정지',exact:true});
        await page.waitForFunction(el=>el.getAttribute('aria-disabled')!=='true',await pause.elementHandle(),{timeout:15000});
        await page.waitForTimeout(1200);
        assert.equal(await page.evaluate(()=>document.querySelector('#nwc-score-audio')?.src.startsWith('blob:')),false);
        await click('일시정지'); await click('재개'); await click('정지');
      }
      await click('플레이어 종료');
      await page.getByRole('button',{name:'NWC 플레이어 먼저 사용하기',exact:true}).waitFor();
      console.log(JSON.stringify({width,probe,pausedPosition:position,errors}));
      assert.deepEqual(errors,[]);
      await page.close();
    }
  } catch (e) {
    for(const context of browser.contexts()) for(const p of context.pages()) {
      console.error((await p.locator('body').innerText()).slice(-6000));
      await p.screenshot({path:path.join(out,'ast-nwc-failure.png')}).catch(()=>{});
    }
    throw e;
  } finally { await browser.close(); }
})().catch(e=>{console.error(e);process.exitCode=1});
