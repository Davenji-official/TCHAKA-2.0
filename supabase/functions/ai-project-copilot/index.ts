import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
};

const MODEL = Deno.env.get("TCHAKA_AI_MODEL") ?? "gpt-5.6-luna";
const MONTHLY_LIMIT = Number(
  Deno.env.get("TCHAKA_AI_MONTHLY_LIMIT") ?? "10",
);

const projectSchema = {
  type: "object",
  additionalProperties: false,
  properties: {
    title: { type: "string", minLength: 3, maxLength: 150 },
    description: { type: "string", maxLength: 4000 },
    problem_statement: { type: "string", maxLength: 3000 },
    solution_description: { type: "string", maxLength: 3000 },
    target_users: {
      type: "array", items: { type: "string", maxLength: 200 }, maxItems: 8,
    },
    category: { type: "string", maxLength: 100 },
    objectives: {
      type: "array", items: { type: "string", maxLength: 300 }, maxItems: 8,
    },
    features: {
      type: "array", items: { type: "string", maxLength: 300 }, maxItems: 12,
    },
    required_skills: {
      type: "array", items: { type: "string", maxLength: 100 }, maxItems: 12,
    },
    team_roles: {
      type: "array", items: { type: "string", maxLength: 150 }, maxItems: 10,
    },
    business_model: { type: "string", maxLength: 1500 },
    risks: {
      type: "array", items: { type: "string", maxLength: 300 }, maxItems: 8,
    },
    next_steps: {
      type: "array", items: { type: "string", maxLength: 300 }, maxItems: 10,
    },
    confidence_note: { type: "string", maxLength: 500 },
  },
  required: [
    "title", "description", "problem_statement", "solution_description",
    "target_users", "category", "objectives", "features", "required_skills",
    "team_roles", "business_model", "risks", "next_steps", "confidence_note",
  ],
};

function json(data: unknown, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: corsHeaders,
  });
}

function cleanIdea(value: unknown): string {
  return typeof value === "string" ? value.trim().slice(0, 6000) : "";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return json({ error: "Méthode non autorisée." }, 405);
  }

  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return json({ error: "Authentification requise." }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publishableKey =
    Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    Deno.env.get("SUPABASE_ANON_KEY");
  const openAiKey = Deno.env.get("OPENAI_API_KEY");

  if (!supabaseUrl || !publishableKey || !openAiKey) {
    return json({ error: "Configuration serveur incomplète." }, 500);
  }

  const supabase = createClient(supabaseUrl, publishableKey, {
    global: { headers: { Authorization: authorization } },
  });

  const { data: authData, error: authError } =
    await supabase.auth.getUser();

  if (authError || !authData.user) {
    return json({ error: "Session invalide ou expirée." }, 401);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Corps JSON invalide." }, 400);
  }

  const action = typeof body.action === "string"
    ? body.action
    : "structure";

  if (action === "usage") {
    const { data, error } = await supabase.rpc(
      "get_ai_generation_usage",
      { p_monthly_limit: MONTHLY_LIMIT },
    );
    if (error) return json({ error: error.message }, 400);
    return json({ usage: Array.isArray(data) ? data[0] : data });
  }

  if (action === "create") {
    const draft = body.draft;
    if (!draft || typeof draft !== "object" || Array.isArray(draft)) {
      return json({ error: "Projet IA invalide." }, 400);
    }

    const d = draft as Record<string, unknown>;
    const { data, error } = await supabase.rpc("create_ai_project", {
      p_title: String(d.title ?? "").slice(0, 150),
      p_description: String(d.description ?? "").slice(0, 4000),
      p_problem_statement: String(d.problem_statement ?? "").slice(0, 3000),
      p_solution_description:
        String(d.solution_description ?? "").slice(0, 3000),
      p_category: String(d.category ?? "").slice(0, 100),
      p_country: String(body.country ?? "").slice(0, 120),
      p_city: String(body.city ?? "").slice(0, 120),
      p_business_model: String(d.business_model ?? "").slice(0, 1500),
      p_objectives: Array.isArray(d.objectives) ? d.objectives : [],
      p_features: Array.isArray(d.features) ? d.features : [],
      p_required_skills:
        Array.isArray(d.required_skills) ? d.required_skills : [],
      p_team_roles: Array.isArray(d.team_roles) ? d.team_roles : [],
      p_target_users: Array.isArray(d.target_users) ? d.target_users : [],
      p_risks: Array.isArray(d.risks) ? d.risks : [],
      p_next_steps: Array.isArray(d.next_steps) ? d.next_steps : [],
      p_confidence_note: String(d.confidence_note ?? "").slice(0, 500),
    });

    if (error) return json({ error: error.message }, 400);
    return json({ project_id: data });
  }

  const idea = cleanIdea(body.idea);
  if (idea.length < 20) {
    return json({
      error: "Décris ton idée avec au moins 20 caractères.",
    }, 400);
  }

  const { data: quotaData, error: quotaError } =
    await supabase.rpc("consume_ai_generation", {
      p_monthly_limit: MONTHLY_LIMIT,
    });

  if (quotaError) return json({ error: quotaError.message }, 400);

  const quota = Array.isArray(quotaData) ? quotaData[0] : quotaData;

  if (!quota?.allowed) {
    return json({
      error: "Tu as atteint ta limite mensuelle de générations IA.",
      usage: quota,
    }, 429);
  }

  const systemPrompt = `
Tu es TCHAKA AI, le copilote officiel de TCHAKA.

Transforme une idée brute en projet collaboratif concret.
N'invente jamais de chiffres, partenaires, validations ou utilisateurs
comme s'ils étaient vérifiés. Si une information manque, fais une
hypothèse raisonnable sans la présenter comme un fait vérifié.

Le résultat est consommé directement par une application.
Respecte strictement le JSON Schema.
Écris en français clair, naturel et orienté action.

Structure un projet réellement exploitable dans TCHAKA :
problème, solution, objectifs, fonctionnalités, compétences,
rôles, modèle économique, risques et prochaines étapes.
Évite les marques et services tiers sauf demande explicite.
`.trim();

  const userPrompt = `
Voici l'idée de l'utilisateur :

${idea}

Produis une structure de projet réaliste, concise et directement
exploitable par TCHAKA.
`.trim();

  let aiResponse: Response;
  try {
    aiResponse = await fetch("https://api.openai.com/v1/responses", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${openAiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: MODEL,
        reasoning: { effort: "low" },
        input: [
          {
            role: "system",
            content: [{ type: "input_text", text: systemPrompt }],
          },
          {
            role: "user",
            content: [{ type: "input_text", text: userPrompt }],
          },
        ],
        text: {
          format: {
            type: "json_schema",
            name: "tchaka_project",
            strict: true,
            schema: projectSchema,
          },
        },
        max_output_tokens: 5000,
      }),
    });
  } catch {
    return json({
      error: "Le service IA est momentanément indisponible.",
    }, 502);
  }

  if (!aiResponse.ok) {
    const providerText = await aiResponse.text();
    console.error("OpenAI error:", providerText.slice(0, 2000));
    return json({
      error: "Le service IA n'a pas pu traiter cette idée.",
    }, 502);
  }

  const payload = await aiResponse.json();
  const outputText = payload?.output_text;

  if (
    typeof outputText !== "string" ||
    outputText.trim().length === 0
  ) {
    return json({
      error: "La réponse IA est vide ou inexploitable.",
    }, 502);
  }

  let project: unknown;
  try {
    project = JSON.parse(outputText);
  } catch {
    return json({
      error: "La réponse IA n'a pas pu être validée.",
    }, 502);
  }

  return json({
    project,
    usage: quota,
    model: MODEL,
  });
});
