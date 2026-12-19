import { JSDOM } from "jsdom";
import { expect, it, vi } from "vitest";
import { ADMIN_HTML } from "../src/adminPage";

it("refreshes class counts after minting without replacing unsaved model settings", async () => {
  const { window } = new JSDOM(ADMIN_HTML, {
    url: "https://api.test/admin",
    runScripts: "dangerously",
  });
  const field = id => window.document.getElementById(id);
  let activeClassCodes = 1;
  window.fetch = async path => {
    if (path === "/v1/admin/class-codes") {
      activeClassCodes = 4;
      return Response.json({ code: "1234-example" });
    }
    if (path === "/v1/admin/model-catalogue") return Response.json({ source: "fallback" });
    return Response.json({
      counts: { activeClassCodes },
      model: { provider: "fixture", model: "saved", baseUrl: "https://models.example.test/v1" },
      usage: [],
      models: [],
    });
  };
  try {
    field("token").value = "test";
    field("login-form").requestSubmit();
    await vi.waitFor(() => expect(field("model").value).toBe("saved"));
    field("model").value = "draft";
    field("api-key").value = "unsaved";
    field("class-number").value = "1234";
    field("expires-at").value = "2030-01-01T12:00";
    field("code-form").requestSubmit();
    await vi.waitFor(() => expect(field("summary").textContent).toContain("4 active class codes"));
    expect(field("code-result").textContent).toContain("1234-example");
    expect(field("model").value).toBe("draft");
    expect(field("api-key").value).toBe("unsaved");
  } finally {
    window.close();
  }
});
