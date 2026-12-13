// Import a portable game into either Workshop and play it with real browser
// touch events. Drawing order cannot decide which button receives an input.
const assert = require('node:assert/strict');
const {pathToFileURL} = require('node:url');
const {chromium}=require('playwright');
const {brief,manuscript}=require('../../family-ios/Review/Originals/CloudPost.json');
const {kind,length,sound}=brief;
manuscript.pages[0].script=[
  'scene C3E3F5 65ABA2',
  'put a ⭐ 35 35 13 still',
  'put b 🌟 40 35 13 still',
  'put light ✨ 35 35 21 still',
  'put cat 🐱 65 70 20 still',
  'put moon 🌙 20 70 20 still',
  'put halo ✨ 20 70 24 still',
  'var step 0',
  'say Tap the left star first.',
  'on tap a if step = 0 -> set step 1; say Now the right star.',
  'on tap b if step = 0 -> say Left first.',
  'on tap b if step = 1 -> set step 2; say Bring the cat to the moon.',
  'on drop cat moon if step = 2 -> win'
].join('\n');
(async()=>{
  const browser=await chromium.launch({headless:true});
  try{
    for (const file of process.argv.slice(2)) {
      for(const width of [320,390,1120]){
        const page=await browser.newPage({viewport:{width,height:900},hasTouch:true,reducedMotion:'reduce'});
        await page.context().setOffline(true);
        await page.goto(pathToFileURL(file).href);
        await page.locator('#import').tap();
        await page.locator('#answer').fill(JSON.stringify({kind,length,sound,manuscript}));
        await page.locator('#open-project').tap();
        await page.locator('#stage').scrollIntoViewIfNeeded();
        async function tap(id){
          const r=await page.locator('[data-actor="'+id+'"]').boundingBox();
          await page.touchscreen.tap(r.x+r.width/2,r.y+r.height/2);
        }
        await tap('a');
        assert.equal(await page.innerText('#prompt'),'Now the right star.','Blocked first tap at '+width);
        await tap('b');
        await tap('cat');await tap('moon');
        assert(await page.locator('#next').isVisible(),'Blocked drop destination at '+width);
        await page.close();
      }
      console.log('PASS overlapping touch areas and inactive artwork during imported game at 3 widths',file);
    }
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
