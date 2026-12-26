import {
  getBannerImages,
  getBrands,
  getCategories,
  getProducts,
  getSections,
  getSettings,
  getStores,
  getSubCategories,
} from "@/routes/api";
import {
  Banner,
  Brand,
  Category,
  FeaturedSection,
  Product,
  Settings,
  Store,
} from "@/types/ApiResponse";

export type HomePageData = {
  settings: Settings;
  categories: Category[];
  banners: {
    top: Banner[];
    carousel: Banner[];
    [key: string]: Banner[];
  };
  products: Product[];
  brands: Brand[];
  stores: Store[];
  sections: FeaturedSection[];
};

type HomePageParams = {
  lat?: string;
  lng?: string;
  access_token?: string;
  homeCategory?: string;
};

export const getHomePageData = async (
  params: HomePageParams = {},
): Promise<HomePageData> => {
  const { lat = "", lng = "", access_token = "", homeCategory = "" } = params;

  let settings: Settings = {} as Settings;
  let categories: Category[] = [];
  let banners: { top: Banner[]; carousel: Banner[] } = {
    top: [],
    carousel: [],
  };
  let products: Product[] = [];
  let brands: Brand[] = [];
  let stores: Store[] = [];
  let sections: FeaturedSection[] = [];

  const isAllCategory = !homeCategory || homeCategory === "all";
  const validCategorySlug = isAllCategory ? undefined : homeCategory;

  try {
    const settingsResponse = await getSettings();
    if (settingsResponse.success && settingsResponse.data) {
      settings = settingsResponse.data;
    }
  } catch (error) {
    console.error("Failed to fetch settings:", error);
  }

  try {
    const categoriesResponse = await (isAllCategory
      ? getSubCategories({
          slug: validCategorySlug,
          latitude: lat || undefined,
          longitude: lng || undefined,
          filter: "top_category",
        })
      : getCategories({
          slug: validCategorySlug,
          latitude: lat || undefined,
          longitude: lng || undefined,
        }));

    if (categoriesResponse.success && categoriesResponse.data) {
      const rawCat = categoriesResponse.data;
      categories = Array.isArray(rawCat)
        ? rawCat
        : (Array.isArray(rawCat.data) ? rawCat.data : []);
    }
  } catch (error) {
    console.error("Failed to fetch categories:", error);
  }

  try {
    const bannersResponse = await getBannerImages({
      scope_category_slug: validCategorySlug,
      per_page: 50,
      latitude: lat || undefined,
      longitude: lng || undefined,
    });

    if (bannersResponse.success && bannersResponse.data) {
      const allBanners = bannersResponse.data.data || {};
      banners = {
        top: allBanners.top || [],
        carousel: allBanners.carousel || [],
      };
    }
  } catch (error) {
    console.error("Failed to fetch banners:", error);
  }

  try {
    const brandsResponse = await getBrands({
      scope_category_slug: validCategorySlug,
      latitude: lat || undefined,
      longitude: lng || undefined,
    });

    if (brandsResponse.success && brandsResponse.data) {
      const rawBrands = brandsResponse.data;
      brands = Array.isArray(rawBrands)
        ? rawBrands
        : (Array.isArray(rawBrands.data) ? rawBrands.data : []);
    }
  } catch (error) {
    console.error("Failed to fetch brands:", error);
  }

  if (lat && lng) {
    try {
      const productsResponse = await getProducts({
        latitude: lat,
        longitude: lng,
        access_token,
        include_child_categories: 0,
        categories: validCategorySlug,
      });

      if (productsResponse.success && productsResponse.data) {
        products = productsResponse.data.data || [];
      }
    } catch (error) {
      console.error("Failed to fetch products:", error);
    }
  }

  try {
    const storesResponse = await getStores({
      latitude: lat || undefined,
      longitude: lng || undefined,
    });

    if (storesResponse.success && storesResponse.data) {
      const rawStores = storesResponse.data;
      stores = Array.isArray(rawStores)
        ? rawStores
        : (Array.isArray(rawStores.data) ? rawStores.data : []);
    }
  } catch (error) {
    console.error("Failed to fetch stores:", error);
  }

  try {
    const sectionsResponse = await getSections({
      latitude: lat || undefined,
      longitude: lng || undefined,
      access_token,
      scope_category_slug: validCategorySlug,
    });

    if (sectionsResponse.success && sectionsResponse.data) {
      const rawData = sectionsResponse.data;
      sections = Array.isArray(rawData)
        ? rawData
        : (Array.isArray(rawData.data) ? rawData.data : []);
    }
  } catch (error) {
    console.error("Failed to fetch sections:", error);
  }

  return {
    settings,
    categories,
    banners,
    products,
    brands,
    stores,
    sections,
  };
};
