export default {
    async queue(batch, env) {
      const events = batch.messages.map((msg) => msg.body);
  
      const res = await fetch(`${env.FASTAPI_PUBLIC_URL}/webhook/r2`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "X-Webhook-Secret": env.WEBHOOK_SECRET,
        },
        body: JSON.stringify({ events }),
      });
  
      if (!res.ok) {
        const errorText = await res.text();
        throw new Error(`DocsController webhook failed (${res.status}): ${errorText}`);
      }
  
      batch.ackAll();
    },
  };
  