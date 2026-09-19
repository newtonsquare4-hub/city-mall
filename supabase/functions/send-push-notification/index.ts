import { serve } from "https://deno.land/std@0.168.0/http/server.ts"
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.38.4"
import { GoogleAuth } from "https://esm.sh/google-auth-library@9.0.0"

const serviceAccount = JSON.parse(Deno.env.get('FIREBASE_SERVICE_ACCOUNT') || '{}')

serve(async (req) => {
  try {
    const { record } = await req.json()
    const { recipient_id, title, body, type, reference_id } = record

    // 1. Setup Supabase Client
    const supabase = createClient(
      Deno.env.get('SUPABASE_URL') ?? '',
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''
    )

    // 2. Get recipient's push tokens
    const { data: tokens, error: tokenError } = await supabase
      .from('user_push_tokens')
      .select('token')
      .eq('user_id', recipient_id)

    if (tokenError || !tokens || tokens.length === 0) {
      return new Response(JSON.stringify({ message: 'No tokens found' }), { status: 200 })
    }

    // 3. Get FCM Access Token
    const auth = new GoogleAuth({
      credentials: serviceAccount,
      scopes: ['https://www.googleapis.com/auth/firebase.messaging'],
    })
    const client = await auth.getClient()
    const accessToken = await client.getAccessToken()

    // 4. Send to each token
    const projectId = serviceAccount.project_id
    const fcmUrl = `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`

    const results = await Promise.all(tokens.map(async (t) => {
      const message = {
        message: {
          token: t.token,
          notification: { title, body },
          data: {
            type,
            reference_id: reference_id || '',
          },
          android: {
            priority: 'high',
            notification: {
              channel_id: 'mova_main_channel',
              click_action: 'FLUTTER_NOTIFICATION_CLICK',
            }
          }
        }
      }

      return fetch(fcmUrl, {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${accessToken.token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(message),
      })
    }))

    return new Response(JSON.stringify({ results: results.length }), { status: 200 })
  } catch (err) {
    return new Response(JSON.stringify({ error: err.message }), { status: 500 })
  }
})
