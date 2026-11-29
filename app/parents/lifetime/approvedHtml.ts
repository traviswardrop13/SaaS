// The route fills the offer actions and status from the parent checkout configuration.
export const approvedHtml = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="robots" content="noindex,nofollow">
  <meta name="theme-color" content="#192849">
  <meta name="description" content="Explore Sona’s speech practice games and books for kids. The Black Friday family offer is $27 for lifetime Premium.">
  <title>Sona for families · Lifetime Premium</title>
  <link rel="icon" href="/icon-192.png">
  <link rel="stylesheet" href="/fonts.css">
  <link rel="stylesheet" href="/parents-lifetime.css">
</head>
<body>
<a class="skip-link" href="#main">Skip to content</a>
<header>
  <nav class="wrap nav" aria-label="Page navigation">
    <a class="brand" href="#main" aria-label="Sona for families"><img src="/assets/site/echo.webp" width="38" height="38" alt="">Sona</a>
    <div class="nav-links"><a href="#inside">Inside Sona</a><a href="#questions">Questions</a><a class="nav-offer" href="#family-offer">Family offer</a></div>
  </nav>
</header>
<main id="main">
  <section class="hero" aria-labelledby="hero-title">
    <div class="wrap hero-grid">
      <div class="pitch">
        <p class="sale-label">Black Friday <span aria-hidden="true">✦</span> For families</p>
        <h1 id="hero-title">Say the word.<br><em>Play the game.</em></h1>
        <p class="lede">Choose the sound your child is working on. Echo gives them a turn to say it, then there’s fruit to slice, music to play, and a story to read together.</p>
        <div class="price"><strong>$27</strong><del aria-label="Regular price $59.99">$59.99</del><span>55% off</span></div>
        <p class="price-note">One payment. Lifetime Premium for your family.</p>
        @@HERO_BUTTON@@
      </div>
      <figure class="stage" aria-label="Fruit Slice and Piano Tiles on iPhone with Echo, Sona’s practice buddy">
        <div class="orbit" aria-hidden="true"></div>
        <span class="spark spark-one" aria-hidden="true">✦</span>
        <span class="spark spark-two" aria-hidden="true">✧</span>
        <div class="handset piano"><div class="screen"><img src="/assets/site/piano.webp" width="712" height="1388" alt="Piano Tiles game screen" fetchpriority="high"></div></div>
        <div class="handset fruit"><div class="screen"><img src="/assets/site/slice.webp" width="712" height="1388" alt="Fruit Slice game screen" fetchpriority="high"></div></div>
        <div class="bubble" aria-hidden="true">Say “rain”!</div>
        <img class="echo" src="/assets/crafted/echo-wave.webp" width="260" height="260" alt="">
      </figure>
    </div>
  </section>

  <section id="inside" class="inside wrap" aria-labelledby="inside-title">
    <div class="section-heading"><div><p class="eyebrow">Inside Sona</p><h2 id="inside-title">What will they play first?</h2></div>
    <p>Follow their interests. Open a favorite game or find a book for the sound they’re practicing.</p></div>
    <ul class="shelf">
      <li><img src="/assets/site/games/slice.webp" width="300" height="300" loading="lazy" alt=""><div><span>Game</span><h3>Fruit Slice</h3></div></li>
      <li><img src="/assets/site/games/tiles.webp" width="300" height="300" loading="lazy" alt=""><div><span>Game</span><h3>Piano Tiles</h3></div></li>
      <li><img src="/assets/books/rory-rainbow/cover.webp" width="768" height="768" loading="lazy" alt=""><div><span>Sound story · R</span><h3>Rory and the Rainbow</h3></div></li>
    </ul>
  </section>

  <section class="offer-section" id="family-offer" aria-labelledby="offer-title">
    <div class="wrap offer-grid">
      <div class="how"><p class="eyebrow">Practice at home</p><h2>A few minutes.<br>A sound of their own.</h2>
        <ol class="steps">
          <li><div><h3>Pick their sound</h3><p>Choose one your child is working on, like R, S, L or TH. A grown-up can change it in Settings.</p></div></li>
          <li><div><h3>Listen, then take a turn</h3><p>For R practice, your child might hear “rain” and get a turn to say it back.</p></div></li>
          <li><div><h3>Let them choose the game</h3><p>Spend the tickets they earn through practice on a round of a favorite game.</p></div></li>
        </ol>
      </div>
      <div class="offer-card">
        <p class="eyebrow">Black Friday family offer</p>
        <h2 id="offer-title">Sona Premium<br>for Families</h2>
        <div class="price"><strong>$27</strong><del aria-label="Regular price $59.99">$59.99</del><span>55% off</span></div>
        <p class="card-terms">Pay once for lifetime access. No subscription.</p>
        <ul class="included"><li>Premium games and sound books</li><li>Practice on iPhone or iPad</li></ul>
        @@OFFER_BUTTON@@
        <p class="status" id="checkout-status">@@CHECKOUT_STATUS@@</p>
      </div>
    </div>
  </section>

  <section class="faq wrap" id="questions" aria-labelledby="questions-title">
    <div><p class="eyebrow">For grown-ups</p><h2 id="questions-title">Family questions</h2></div>
    <div class="answers">
      <details><summary>Will I be billed every month?</summary><p>No. The $27 family offer is a single payment for lifetime Premium access.</p></details>
      <details><summary>Can we practice a sound from speech therapy?</summary><p>Yes. Pick the sound your child’s speech therapist has asked you to practice. You can update it in Grown-ups as their focus changes.</p></details>
      <details><summary>Where is my child’s speech checked?</summary><p>Sona checks speech on your iPhone or iPad. Your child’s audio stays on the device.</p></details>
      <details><summary>Who’s behind Sona?</summary><p>Built with Rachel, MS, CF-SLP, a pediatric speech-language pathologist in her clinical fellowship. Sona is for speech practice at home.</p></details>
    </div>
  </section>
</main>
<footer><div class="wrap footer"><a href="#main" class="brand" aria-label="Sona, back to top"><img src="/icon-192.png" width="32" height="32" alt="">Sona</a><a href="mailto:hello@speaksona.com">Email Sona</a></div></footer>
</body>
</html>`;
