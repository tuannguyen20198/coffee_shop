// Hàm thuần cho combo: hết món / số suất của combo theo món bên trong.

// Gắn combo_items cho từng món; combo hết khi một món bên trong hết, số combo còn lại theo món ít nhất.
function applyCombos(products, comboItems) {
  const byId = new Map(products.map((p) => [Number(p.id), p]));
  return products.map((p) => {
    const parts = comboItems
      .filter((c) => Number(c.combo_id) === Number(p.id))
      .map((c) => ({ product_id: Number(c.product_id), name: c.name, quantity: c.quantity }));
    const out = { ...p, combo_items: parts };
    for (const part of parts) {
      const inner = byId.get(part.product_id);
      if (!inner) continue;
      if (inner.sold_out) {
        out.sold_out = true;
        out.sold_out_part = part.name; // để quầy biết phải bán lại món nào
      }
      if (inner.remaining !== null && inner.remaining !== undefined) {
        const most = Math.floor(inner.remaining / part.quantity);
        out.remaining = out.remaining === null || out.remaining === undefined ? most : Math.min(out.remaining, most);
      }
    }
    return out;
  });
}

module.exports = { applyCombos };
