// Usage: node tools/check_indy_duel_replay.cjs <absolute preview.html> <node_modules>
// Exercises the generated replay, including seek, decision navigation and playback.
const { chromium } = require(require.resolve('playwright', {paths:[process.argv[3]]}));
const {pathToFileURL} = require('node:url');
const path = require('node:path');
(async()=>{
  const browser=await chromium.launch({headless:true,channel:process.env.REPLAY_BROWSER_CHANNEL||'msedge'});
  const page=await browser.newPage({viewport:{width:800,height:1100}});
  const errors=[];page.on('pageerror',e=>errors.push(e.message));
  await page.goto(pathToFileURL(process.argv[2]).href);
  const frame=page.frameLocator('iframe');
  await frame.locator('#duel-clock').waitFor();
  const carCount=await frame.locator('#duel-data').evaluate(el=>JSON.parse(el.textContent).drivers.length);
  if(await frame.locator('.duel-detail').count()!==carCount)throw Error('Missing driver details');
  if(await frame.locator('#duel-run-label').isVisible()){
    const expected=await frame.locator('#duel-data').evaluate(el=>{
      const d=JSON.parse(el.textContent);
      const result={};
      for(const [name,run] of [['after',d],['before',d.baseline]]){
        const f=run.frames.find(f=>f[0]===31);
        result[name]={speed:f[1][1][4].toFixed(1),state:run.events.findLast(e=>e.car===1&&e.t<=31).state};
      }
      return result;
    });
    await frame.locator('#duel-time').fill('31');
    await frame.locator('#duel-time').dispatchEvent('input');
    if(!(await frame.locator('.duel-metrics').nth(1).innerText()).includes(expected.after.speed))throw Error('After-run speed does not match the trace');
    const comparisonTime=await frame.locator('#duel-time').inputValue();
    await frame.locator('#duel-run').selectOption('before');
    if(!(await frame.locator('.duel-metrics').nth(1).innerText()).includes(expected.before.speed))throw Error('Before-run speed does not match the trace');
    if(!(await frame.locator('.duel-raw').nth(1).innerText()).includes(expected.before.state))throw Error('Before-run decision does not match the trace');
    if(await frame.locator('#duel-time').inputValue()!==comparisonTime)throw Error('Comparison changed time');
    await frame.locator('#duel-run').selectOption('after');
    await frame.locator('#duel-time').fill('0');
    await frame.locator('#duel-time').dispatchEvent('input');
  }
  const next=frame.locator('#duel-next');
  await next.click();
  const after=await frame.locator('#duel-time').inputValue();
  if(+after<=0)throw Error('Next decision did not advance');
  await frame.locator('#duel-prev').click();
  if(+(await frame.locator('#duel-time').inputValue())!==0)throw Error('Previous decision failed');
  await frame.locator('#duel-time').fill('29');
  await frame.locator('#duel-time').dispatchEvent('input');
  const axis=await frame.locator('#duel-close').evaluate(el=>{
    const texts=[...el.querySelectorAll('text')];
    const inward=texts.find(e=>e.textContent==='Inward (−m)'),outward=texts.find(e=>e.textContent==='Outward (+m)');
    const marks=[...el.querySelectorAll('[data-car]')];
    return {inward:+inward.getAttribute('y'),outward:+outward.getAttribute('y'),positions:marks.map(e=>[+e.dataset.lateral,+e.getAttribute('y')]),count:marks.length};
  });
  if(axis.count!==carCount||axis.inward>=axis.outward)throw Error('Wrong car count or axis labels');
  for(const a of axis.positions)for(const b of axis.positions)if(a[0]<b[0]&&a[1]>=b[1])throw Error('Lateral coordinates were not inverted');
  const output=path.dirname(process.argv[2]);
  await page.screenshot({path:path.join(output,'replay-desktop.png'),fullPage:true});
  await frame.locator('#duel-play').click();
  await page.waitForTimeout(350);
  await frame.locator('#duel-play').click();
  if(+(await frame.locator('#duel-time').inputValue())<=29)throw Error('Playback did not advance');
  await frame.locator('#duel-time').fill(await frame.locator('#duel-time').getAttribute('max'));
  await frame.locator('#duel-time').dispatchEvent('input');
  if(!(await frame.locator('#duel-next').isDisabled()))throw Error('End navigation not bounded');
  await page.setViewportSize({width:360,height:1200});
  await frame.locator('#duel-time').fill('29');
  await frame.locator('#duel-time').dispatchEvent('input');
  await page.screenshot({path:path.join(output,'replay-mobile.png'),fullPage:true});
  const overflow=await frame.locator('#indy-duel').evaluate(el=>el.scrollWidth>el.clientWidth+1);
  if(overflow)throw Error('Narrow replay overflows');
  if(errors.length)throw Error(errors.join('\n'));
  console.log(JSON.stringify({passed:true,cars:carCount,inward_above_outward:true,next_decision_s:after,browser_errors:errors}));
  await browser.close();
})().catch(e=>{console.error(e);process.exit(1)});
