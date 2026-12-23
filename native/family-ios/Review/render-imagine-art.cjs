// Reuse the workshop's illustrated hero as the native editor's banner.
const path = require('node:path');
const {createRequire}=require('node:module');
const {pathToFileURL}=require('node:url');
const web=path.resolve(process.argv[2]);
const {chromium}=createRequire(path.join(web,'package.json'))('playwright');
async function render(){
    const browser=await chromium.launch({headless:true});
    try {
        const page=await browser.newPage({viewport:{width:400,height:880},deviceScaleFactor:3,reducedMotion:'reduce'});
        await page.context().setOffline(true);
        await page.goto(pathToFileURL(path.resolve(process.argv[3])).href);
        await page.addStyleTag({content:'#ip-art{border-radius:0!important;box-shadow:none!important;aspect-ratio:2.12!important;}'});
        const hero=page.locator('#ip-art');
        await hero.waitFor({state:'visible',timeout:5000});
        await hero.screenshot({animations:'disabled',path:path.join(__dirname,'../SonaNativePreview/Content/StudioImagineHeader.png')});
    } finally {await browser.close();}
}
render().catch(e=>{console.error(e);process.exitCode=1});
