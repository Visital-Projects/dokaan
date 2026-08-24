import { GetServerSideProps } from "next";
import { getSettings, getSpecificStore, getSidebarFilters } from "@/routes/api";
import React, {
  useEffect,
  useMemo,
} from "react";
import { isSSR } from "@/helpers/getters";
import MyBreadcrumbs from "@/components/custom/MyBreadcrumbs";
import PageHeader from "@/components/custom/PageHeader";
import StoreProfileSkeleton from "@/components/Skeletons/StoreProfileSkeleton";
import { Store, Category } from "@/types/ApiResponse";
import { NextPageWithLayout } from "@/types";
import { getAccessTokenFromContext } from "@/helpers/auth";
import { useRouter } from "next/router";
import { formatString } from "@/helpers/validator";
import { ShoppingCart, AppWindow } from "lucide-react";
import { loadTranslations } from "../../../../i18n";
import DynamicSEO from "@/SEO/DynamicSEO";
import {
  generateStoreSchema,
  generateBreadcrumbSchema,
  generateMetaDescription,
} from "@/helpers/seo";
import { useTranslation } from "react-i18next";
import { getUserLocationFromContext } from "@/helpers/functionalHelpers";
import StoreProfile from "@/components/StoreProfile";
import useSWR from "swr";
import { trackStoreView } from "@/lib/analytics";
import { useSettings } from "@/contexts/SettingsContext";
import { getCookie } from "@/lib/cookies";
import { UserLocation } from "@/components/Location/types/LocationAutoComplete.types";

interface StoreProductsPageProps {
  error?: string;
  storeSlug: string;
  initialStore: Store | null;
  initialStoreCategories?: Category[];
}

const StoreProductsPage: NextPageWithLayout<StoreProductsPageProps> = ({
  storeSlug,
  initialStore,
  initialStoreCategories = [],
}) => {
  const router = useRouter();
  const { t } = useTranslation();
  const { isSingleVendor } = useSettings();
  const slug = storeSlug || (router.query.slug as string);

  const { data: storeData, isLoading: isStoreLoading } = useSWR<
    Store | undefined
  >(
    `/stores/${slug}`,
    async () => {
      if (!slug) return undefined;
      const res = await getSpecificStore(slug);
      return res.data || undefined;
    },
    {
      revalidateOnFocus: false,
      revalidateOnReconnect: false,
      revalidateOnMount: !isSSR(),
    },
  );

  const store = initialStore || storeData;

  const { data: sidebarFiltersData } = useSWR(
    store ? `/stores/${slug}/filters` : null,
    async () => {
      const { lat = "", lng = "" } =
        (getCookie("userLocation") as UserLocation) || {};
      const res = await getSidebarFilters({
        latitude: lat,
        longitude: lng,
        categories: "",
        brands: "",
        attribute_values: "",
        type: "store",
        value: slug,
      });
      return res.success && res.data ? res.data : null;
    },
    {
      revalidateOnFocus: false,
      revalidateOnReconnect: false,
    }
  );

  const categoriesList = useMemo(() => {
    return sidebarFiltersData?.categories || initialStoreCategories || [];
  }, [sidebarFiltersData, initialStoreCategories]);

  useEffect(() => {
    if (store) {
      trackStoreView(store.slug, store.name);
    }
  }, [store]);

  const handleCategorySelect = (categorySlug: string) => {
    router.push(`/stores/${slug}/category/${categorySlug}`);
  };

  useEffect(() => {
    if (isSingleVendor) {
      router.replace("/");
    }
  }, [isSingleVendor, router]);

  const totalStoreProducts = useMemo(() => {
    return categoriesList.reduce((acc, cat) => acc + (cat.product_count || 0), 0);
  }, [categoriesList]);

  const storeSchema = store ? generateStoreSchema(store) : null;
  const breadcrumbSchema = generateBreadcrumbSchema([
    { name: "Home", url: "/" },
    { name: t("pages.storeProductsPage.breadcrumbs.stores"), url: "/stores" },
    { name: store?.name || formatString(slug), url: `/stores/${slug}` },
  ]);

  const metaDescription = store
    ? generateMetaDescription(
        store.description ||
          `${store.name} - Shop quality products from this store`,
        160,
      )
    : t("pages.storeProductsPage.subtitle");

  if (isSingleVendor) return null;

  return (
    <>
      {store ? (
        <DynamicSEO
          title={store.name}
          description={metaDescription}
          keywords={`${store.name}, store, shop, products`}
          canonical={`/stores/${slug}`}
          ogType="website"
          ogTitle={store.name}
          ogDescription={metaDescription}
          ogImage={store.logo}
          ogImageAlt={store.name}
          jsonLd={[storeSchema, breadcrumbSchema].filter(Boolean)}
        />
      ) : (
        <DynamicSEO
          title={t("pageTitle.store-products")}
          description={t("pages.storeProductsPage.subtitle")}
          canonical={`/stores/${slug}`}
        />
      )}

      <div className="min-h-screen">
        <MyBreadcrumbs
          breadcrumbs={[
            {
              href: "/stores",
              label: t("pages.storeProductsPage.breadcrumbs.stores"),
            },
            { href: `/stores/${slug}`, label: store?.name || formatString(slug) },
          ]}
        />

        <PageHeader
          title={store?.name || t("pages.storeProductsPage.title")}
          subtitle={t("shop_by_category") || "Shop by Category"}
        />
        
        <div className="flex flex-col justify-center items-center gap-8 max-w-7xl mx-auto w-full px-4">
          {isStoreLoading && !store ? (
            <StoreProfileSkeleton />
          ) : store ? (
            <StoreProfile store={store} />
          ) : null}

          {categoriesList.length > 0 && (
            <div className="w-full py-4 mb-4">
              <h3 className="text-lg font-bold mb-4 text-foreground flex items-center gap-2">
                <AppWindow size={20} className="text-primary" />
                {t("shop_by_category") || "Shop by Category"}
              </h3>
              
              <div 
                style={{ scrollbarWidth: 'none', msOverflowStyle: 'none' }}
                className="flex gap-4 overflow-x-auto no-scrollbar pb-3 sm:grid sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 sm:overflow-x-visible sm:pb-0"
              >
                {/* "All" Card */}
                <button
                  onClick={() => handleCategorySelect("all")}
                  className="flex-none w-36 sm:w-auto p-4 rounded-xl text-left border border-default-200 dark:border-default-800 bg-content1 hover:bg-default-50 hover:shadow-md transition-all duration-300 hover:scale-105 active:scale-95 flex flex-col justify-between h-36"
                >
                  <div className="w-12 h-12 rounded-lg flex items-center justify-center mb-2 bg-primary/10 text-primary">
                    <ShoppingCart size={24} />
                  </div>
                  <div>
                    <p className="font-semibold text-sm line-clamp-1">
                      {t("all") || "All"}
                    </p>
                    <p className="text-xs mt-0.5 text-default-500">
                      {totalStoreProducts ? `${totalStoreProducts} ${t("products") || "Products"}` : `0 ${t("products") || "Products"}`}
                    </p>
                  </div>
                </button>

                {/* Category Cards */}
                {categoriesList.map((cat) => {
                  return (
                    <button
                      key={cat.id}
                      onClick={() => handleCategorySelect(cat.slug)}
                      className="flex-none w-36 sm:w-auto p-4 rounded-xl text-left border border-default-200 dark:border-default-800 bg-content1 hover:bg-default-50 hover:shadow-md transition-all duration-300 hover:scale-105 active:scale-95 flex flex-col justify-between h-36"
                    >
                      <div className="w-12 h-12 rounded-lg flex items-center justify-center overflow-hidden mb-2 p-1 bg-default-100">
                        {cat.image ? (
                          <img 
                            src={cat.image} 
                            alt={cat.title} 
                            className="w-full h-full object-cover rounded-md" 
                          />
                        ) : (
                          <AppWindow size={24} className="text-default-400" />
                        )}
                      </div>
                      <div>
                        <p className="font-semibold text-sm line-clamp-1">
                          {cat.title}
                        </p>
                        <p className="text-xs mt-0.5 text-default-500">
                          {cat.product_count} {t("products") || "Products"}
                        </p>
                      </div>
                    </button>
                  );
                })}
              </div>
            </div>
          )}
        </div>
      </div>
    </>
  );
};

export const getServerSideProps: GetServerSideProps | undefined = isSSR()
  ? async (context) => {
      try {
        const { slug } = context.params || {};
        const access_token = (await getAccessTokenFromContext(context)) || "";
        const { lat = "", lng = "" } =
          (await getUserLocationFromContext(context)) || {};
        await loadTranslations(context);

        if (!slug || Array.isArray(slug)) {
          return {
            notFound: true,
          };
        }

        const settings = await getSettings();
        const store = await getSpecificStore(slug);

        let initialStoreCategories: Category[] = [];
        try {
          const sidebarFilters = await getSidebarFilters({
            latitude: lat,
            longitude: lng,
            categories: "",
            brands: "",
            attribute_values: "",
            type: "store",
            value: slug,
            access_token,
          });
          initialStoreCategories = sidebarFilters.success && sidebarFilters.data ? sidebarFilters.data.categories : [];
        } catch (filterErr) {
          console.error("Failed to load initial store categories:", filterErr);
        }

        const systemSettings = settings?.data?.find(
          (s: { variable: string }) => s.variable === "system",
        )?.value as { systemVendorType?: string } | undefined;
        if (systemSettings?.systemVendorType === "single") {
          return { redirect: { destination: "/", permanent: false } };
        }

        return {
          props: {
            initialSettings: settings.data,
            storeSlug: slug,
            initialStore: store.data,
            initialStoreCategories,
          },
        };
      } catch (err) {
        console.error("Error in getServerSideProps:", err);
        return {
          props: {
            initialSettings: null,
            initialStore: null,
            storeSlug: "",
            error:
              err instanceof Error
                ? err.message
                : "An error occurred during SSR",
          },
        };
      }
    }
  : undefined;

export default StoreProductsPage;
