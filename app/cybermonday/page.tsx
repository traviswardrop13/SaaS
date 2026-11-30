import type { Metadata } from "next";
import {
  ANNUAL_OFFER, ANNUAL_FIRST_CENTS, ANNUAL_RENEWAL_CENTS, ANNUAL_OFF_CENTS, annualOfferOpen,
} from "@/lib/slpAnnualOffer";
import { CheckoutButton } from "./checkout-button";
import "./offer.css";

export const dynamic = "force-dynamic";

const usd = (cents: number) => new Intl.NumberFormat("en-US", { style: "currency", currency: "USD" }).format(cents / 100);
const firstYear = usd(ANNUAL_FIRST_CENTS);
const renewal = usd(ANNUAL_RENEWAL_CENTS);
const schoolFamilies = 50;
const monthlyFamily = 999;
const monthlyLite = 999;

export const metadata: Metadata = {
  title: "Cyber Monday · Sona Pro for your caseload",
  description: "One year of Sona Pro for one clinician and unlimited family logins. Get the Cyber Monday first-year offer and see exactly how annual billing works.",
  robots: { index: false, follow: true },
  alternates: { canonical: "https://www.speaksona.com/cybermonday" },
};

export default function CyberMonday() {
  const open = annualOfferOpen();
  return (
    <div className="cm">
      <a className="cm-skip" href="#offer">Skip to the annual offer</a>
      <header className="cm-nav">
        <div className="cm-wrap cm-nav-inner">
          <a className="cm-brand" href="/" aria-label="Sona home"><img src="/assets/site/echo.webp" width="42" height="42" alt="" />Sona</a>
          <nav aria-label="Clinician navigation"><a className="cm-compare-link" href="#comparison">Compare prices</a><a className="cm-signin" href="/slp-login.html">Clinician sign in <span aria-hidden="true">↗</span></a></nav>
        </div>
      </header>
      <main>
        <section className="cm-hero" aria-labelledby="offer-title" id="offer">
          <div className="cm-wrap cm-hero-layout">
            <div className="cm-offer-copy">
              <p className="cm-kicker">Cyber Monday <span aria-hidden="true">·</span> For SLPs &amp; SLPAs</p>
              <h1 id="offer-title">One plan for your <em>whole caseload.</em></h1>
              <p className="cm-intro">Play speech games in session. Send personalized homework and a family login home with every child you see.</p>
              <div className="cm-price"><strong>{firstYear}</strong><span>first year<br /><b>due today</b></span></div>
              <p className="cm-discount">{(ANNUAL_OFF_CENTS / ANNUAL_RENEWAL_CENTS * 100).toFixed(1)}% off the {renewal} annual price for year one.</p>
              <p className="cm-offer-terms">Then {renewal} each year until canceled. Cancel anytime.</p>
              <CheckoutButton open={open} offer={ANNUAL_OFFER} firstYear={firstYear} />
            </div>
            <div className="cm-art" aria-label="Fruit Slice from the Sona family app, with Echo the practice buddy" role="img">
              <div className="cm-disc" />
              <div className="cm-phone"><img src="/assets/site/slice.webp" alt="" width="712" height="1388" fetchPriority="high" /></div>
              <img className="cm-echo" src="/assets/crafted/echo-cheer.webp" width="512" height="512" alt="" />
              <span className="cm-star cm-star-a" aria-hidden="true">✦</span><span className="cm-star cm-star-b" aria-hidden="true">✦</span>
            </div>
          </div>
        </section>
        <section className="cm-wrap cm-benefits" aria-labelledby="included-heading">
          <h2 id="included-heading">What your year includes</h2>
          <ul className="cm-benefit-list">
            <li><img src="/assets/site/games/soccer.webp" alt="" width="75" height="75" loading="lazy" /><div><h3>Games in your sessions</h3><p>Choose a game from your clinician dashboard and play it together.</p></div></li>
            <li><img src="/assets/crafted/home-books.webp" alt="" width="75" height="75" loading="lazy" /><div><h3>Homework you choose</h3><p>Draft practice with AI, review it, then share it with the family.</p></div></li>
            <li><img src="/assets/site/games/glide.webp" alt="" width="75" height="75" loading="lazy" /><div><h3>Unlimited family logins</h3><p>Families get the games and books at home. There’s no extra charge per child.</p></div></li>
          </ul>
        </section>
        <section className="cm-comparison" id="comparison" aria-labelledby="value-heading">
          <div className="cm-wrap cm-value-layout">
            <div className="cm-value-copy">
              <p className="cm-kicker">A school caseload example</p>
              <h2 id="value-heading">What would 50 family plans cost?</h2>
              <p>School-based SLPs reported a median caseload of 50 students in ASHA’s 2026 Schools Survey. Here’s what separate U.S. monthly subscriptions would add up to for that many families and one clinician.</p>
              <p className="cm-sources"><a href="https://www.asha.org/siteassets/surveys/2026-schools-survey-slp-caseload.pdf">ASHA Schools Survey (PDF)</a> <span aria-hidden="true">·</span> <a href="https://apps.apple.com/us/app/sona-speech-practice-for-kids/id6785755867">U.S. App Store prices</a> <span aria-hidden="true">·</span> <a href="/plans#pricing">Sona Lite pricing</a></p>
            </div>
            <div className="cm-math">
              <dl>
                <div><dt>{schoolFamilies} family accounts<small>Sona Monthly at {usd(monthlyFamily)} each</small></dt><dd>{usd(schoolFamilies * monthlyFamily)}</dd></div>
                <div><dt>One clinician account<small>Sona Lite for the clinician’s own device</small></dt><dd>{usd(monthlyLite)}</dd></div>
                <div className="cm-total"><dt>Separate plans</dt><dd>{usd(schoolFamilies * monthlyFamily + monthlyLite)}<small>per month combined</small></dd></div>
              </dl>
              <p>Your annual Pro plan covers one clinician and all their families. This example illustrates separate retail prices. Families on your plan pay $0.</p>
            </div>
          </div>
        </section>
        <section className="cm-wrap cm-bottom" aria-labelledby="terms-heading">
          <div><p className="cm-kicker">Sona Pro annual</p><h2 id="terms-heading">Save ${ANNUAL_OFF_CENTS / 100} on year one.</h2><p>{(ANNUAL_OFF_CENTS / ANNUAL_RENEWAL_CENTS * 100).toFixed(1)}% off the {renewal} annual renewal price. Pay {firstYear} upfront for the first year, then {renewal} annually until canceled.</p></div>
          <a className="cm-back" href="#offer">View annual offer <span aria-hidden="true">↑</span></a>
        </section>
      </main>
      <footer className="cm-footer"><div className="cm-wrap"><span>Sona</span><nav aria-label="Legal and support"><a href="/support">Support</a><a href="/privacy">Privacy</a><a href="/terms">Terms</a></nav></div></footer>
    </div>
  );
}
