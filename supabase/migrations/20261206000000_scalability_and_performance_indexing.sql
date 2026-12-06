-- MOVA HIGH-SCALE DATABASE INDEXING & SCALABILITY OPTIMIZATION

-- 1. MESSAGES TABLE INDEXES FOR SCALABLE CHAT & UNREAD BADGES
CREATE INDEX IF NOT EXISTS idx_messages_conversation_lookup ON public.messages(sender_id, receiver_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_messages_unread_count ON public.messages(receiver_id, read_at, created_at DESC);

-- 2. PRODUCTS TABLE COMPOSITE INDEXES FOR FAST PAGINATED FEED & FILTERS
CREATE INDEX IF NOT EXISTS idx_products_feed_composite ON public.products(visibility, post_type, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_products_category_location_created ON public.products(category, location, created_at DESC);

-- 3. BUSINESSES TABLE INDEXES FOR DIRECTORY & SEARCH
CREATE INDEX IF NOT EXISTS idx_businesses_location_category ON public.businesses(location, category);
CREATE INDEX IF NOT EXISTS idx_businesses_created_desc ON public.businesses(created_at DESC);

-- 4. SAVED & LIKED PRODUCTS INDEXES FOR INSTANT LIKE/SAVE BATCH LOOKUPS
CREATE INDEX IF NOT EXISTS idx_product_likes_pair ON public.product_likes(user_id, product_id);
CREATE INDEX IF NOT EXISTS idx_saved_products_pair ON public.saved_products(user_id, product_id);

-- 5. FOLLOWS TABLE COMPOSITE INDEXES FOR ACTIVITY STREAMS
CREATE INDEX IF NOT EXISTS idx_follows_pair_composite ON public.follows(follower_id, following_id);
CREATE INDEX IF NOT EXISTS idx_follows_business_follower ON public.follows(business_id, follower_id);

-- 6. SERVICE PROVIDERS INDEXES FOR SERVICES MARKETPLACE
CREATE INDEX IF NOT EXISTS idx_service_providers_directory ON public.service_providers(category, location, is_active, is_available);
