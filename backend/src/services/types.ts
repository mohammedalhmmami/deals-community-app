export interface DealsQuery {
  page: number;
  limit: number;
  city?: string;
  district?: string;
  category?: string;
  sort: 'latest' | 'highest_discount' | 'popular' | 'ending_soon';
  search?: string;
  min_discount?: number;
  deal_type?: 'in_store' | 'online' | 'both';
  verified_only?: boolean;
  lat?: number;
  lng?: number;
  radius: number;
}

export interface NearbyQuery {
  page: number;
  limit: number;
  lat: number;
  lng: number;
  radius: number;
  category?: string;
  min_discount?: number;
}
