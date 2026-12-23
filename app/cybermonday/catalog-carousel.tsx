"use client";

import { useEffect, useId, useRef, useState } from "react";
import "./catalog-carousel.css";

type CatalogItem = readonly [art: string, title: string];

const games: CatalogItem[] = [
  ["slice", "Fruit Slice"],
  ["tiles", "Piano Tiles"],
  ["stack", "Block Stacker"],
  ["run", "Sound Sprint"],
  ["glide", "Flappy Glide"],
  ["hoops", "Hoops"],
  ["soccer", "Soccer Goal"],
  ["dino", "Dino Dig"],
  ["feed", "Feed Echo"],
  ["bubbles", "Bubble Pop"],
];

const books: CatalogItem[] = [
  ["rory-rainbow", "Rory and the Rainbow"],
  ["sid-the-seagull", "Sid the Seagull"],
  ["shay-the-shy-shark", "Shay the Shy Shark"],
  ["leo-lucky-leaf", "Leo’s Lucky Leaf"],
  ["theo-thunder-day", "Theo’s Thunder Day"],
  ["rosie-red-wagon", "Rosie and the Red Wagon"],
  ["sam-sailboat", "Sam’s Sailboat"],
  ["sophie-silly-soup", "Sophie’s Silly Soup"],
  ["leon-lantern", "Leon’s Lantern"],
  ["chip-the-chipmunk", "Chip the Chipmunk"],
];

function CatalogRow({ title, items, kind }: { title: string; items: CatalogItem[]; kind: "game" | "book" }) {
  const id = useId();
  const row = useRef<HTMLUListElement>(null);
  const [edges, setEdges] = useState({ start: true, end: false });

  useEffect(() => {
    const list = row.current;
    if (!list) return;
    function update() {
      if (!list) return;
      const start = list.scrollLeft <= 1;
      const end = list.scrollLeft >= list.scrollWidth - list.clientWidth - 1;
      setEdges(previous => previous.start === start && previous.end === end ? previous : { start, end });
    }
    update();
    const observer = new ResizeObserver(update);
    observer.observe(list);
    list.addEventListener("scroll", update, { passive: true });
    return () => {
      observer.disconnect();
      list.removeEventListener("scroll", update);
    };
  }, []);

  function move(direction: number) {
    const list = row.current;
    const item = list?.firstElementChild;
    if (!list || !item) return;
    const gap = parseFloat(getComputedStyle(list).columnGap) || 0;
    const width = item.getBoundingClientRect().width + gap;
    const visible = Math.max(1, Math.floor((list.clientWidth + gap) / width));
    list.scrollBy({ left: direction * visible * width });
  }

  return (
    <div className="cm-catalog-row">
      <div className="cm-catalog-row-heading">
        <h3 id={id + "-heading"}>{title}</h3>
        <div className="cm-catalog-controls">
          <button type="button" aria-controls={id} aria-label={"Previous " + title.toLowerCase()} disabled={edges.start} onClick={() => move(-1)}><span aria-hidden="true">←</span></button>
          <button type="button" aria-controls={id} aria-label={"Next " + title.toLowerCase()} disabled={edges.end} onClick={() => move(1)}><span aria-hidden="true">→</span></button>
        </div>
      </div>
      <ul className="cm-catalog-track" id={id} aria-labelledby={id + "-heading"} tabIndex={0} ref={row}
        onKeyDown={event => {
          if (event.key !== "ArrowRight" && event.key !== "ArrowLeft") return;
          event.preventDefault();
          move(event.key === "ArrowRight" ? 1 : -1);
        }}>
        {items.map(([art, name]) => (
          <li key={art}>
            <img alt="" width="240" height="240" loading="lazy" decoding="async"
              src={kind === "game" ? "/assets/site/games/" + art + ".webp" : "/assets/books/" + art + "/cover.webp"} />
            <span>{name}</span>
          </li>
        ))}
      </ul>
    </div>
  );
}

export function CyberCatalogCarousel() {
  const titleId = useId();
  return (
    <section className="cm-catalog" aria-labelledby={titleId}>
      <div className="cm-catalog-inner">
        <h2 id={titleId}>Games and picture books</h2>
        <CatalogRow title="Games" kind="game" items={games} />
        <CatalogRow title="Picture books" kind="book" items={books} />
      </div>
    </section>
  );
}
