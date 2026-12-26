import { FC, useState, useRef, memo, useEffect, useMemo } from "react";
import { Swiper, SwiperSlide } from "swiper/react";
import type { Swiper as SwiperType } from "swiper";

import { Navigation, Pagination, Mousewheel, Autoplay } from "swiper/modules";
import ProductImgSectionSkeleton from "@/components/Skeletons/ProductImgSectionSkeleton";
import Lightbox from "yet-another-react-lightbox";
import Thumbnails from "yet-another-react-lightbox/plugins/thumbnails";
import { ProductVariant } from "@/types/ApiResponse";

interface ProductImgSectionProps {
  allImages: string[];
  isVertical: boolean;
  isLoading: boolean;
  video?: {
    url?: string | null;
    type?: "self_hosted" | "youtube" | null;
  } | null;
  variants?: ProductVariant[];
  selectedVariant?: ProductVariant | null;
  variantImagesStartIndex?: number;
}

interface GalleryImageState {
  src: string;
  hasError: boolean;
  isLoaded: boolean;
}

const GalleryImage: FC<{
  src: string;
  alt: string;
  className: string;
  onClick?: () => void;
}> = ({ src, alt, className, onClick }) => {
  const [imageState, setImageState] = useState<GalleryImageState>({
    src,
    hasError: false,
    isLoaded: false,
  });
  const currentImageState: GalleryImageState =
    imageState.src === src
      ? imageState
      : { src, hasError: false, isLoaded: false };
  const { hasError, isLoaded } = currentImageState;

  if (hasError) {
    return (
      <div className="w-full h-full flex items-center justify-center bg-gray-100 dark:bg-gray-900 text-xs text-gray-500">
        Image unavailable
      </div>
    );
  }

  return (
    <div className="relative w-full h-full flex items-center justify-center overflow-hidden">
      {!isLoaded && (
        <div className="absolute inset-0 animate-pulse bg-gray-200 dark:bg-gray-800" />
      )}
      <img
        src={src || ""}
        alt={alt}
        className={`${className} block ${isLoaded ? "opacity-100" : "opacity-0"} transition-opacity duration-200`}
        loading="lazy"
        onLoad={() =>
          setImageState({
            src,
            hasError: false,
            isLoaded: true,
          })
        }
        onError={() =>
          setImageState({
            src,
            hasError: true,
            isLoaded: false,
          })
        }
        onClick={onClick}
      />
    </div>
  );
};

const ProductImgSection: FC<ProductImgSectionProps> = memo(
  ({
    allImages,
    isVertical,
    isLoading,
    video,
    variants = [],
    selectedVariant = null,
    variantImagesStartIndex = 0,
  }) => {
    const dedupedImages = useMemo(
      () => Array.from(new Set(allImages.filter(Boolean))),
      [allImages]
    );
    const totalSlides = dedupedImages.length + (video?.url ? 1 : 0);
    const [activeIndex, setActiveIndex] = useState(0);
    const mainSwiperRef = useRef<SwiperType | null>(null);
    const thumbnailSwiperRef = useRef<SwiperType | null>(null);
    const [zoomPosition, setZoomPosition] = useState({ x: 0, y: 0 });
    const [isHover, setIsHover] = useState(false);
    const [lightboxIndex, setLightboxIndex] = useState<number | null>(null);
    const [videoPosterState, setVideoPosterState] = useState<{
      videoUrl: string | null;
      poster: string | null;
    }>({
      videoUrl: null,
      poster: null,
    });

    // Switch to variant's image when variant changes
    useEffect(() => {
      if (selectedVariant && variants.length > 0) {
        const selectedVariantImage = selectedVariant.image;
        const imageIndex = selectedVariantImage
          ? dedupedImages.findIndex((image) => image === selectedVariantImage)
          : -1;

        if (imageIndex !== -1 && imageIndex < dedupedImages.length) {
          // Only update swiper slides, activeIndex will be updated by onSlideChange
          if (totalSlides > 1) {
            mainSwiperRef.current?.slideToLoop(imageIndex);
          } else {
            mainSwiperRef.current?.slideTo(imageIndex);
          }
          thumbnailSwiperRef.current?.slideTo(imageIndex);
          return;
        }

        const variantIndex = variants.findIndex((v) => v.id === selectedVariant.id);
        if (variantIndex !== -1) {
          const fallbackIndex = variantImagesStartIndex + variantIndex;
          if (fallbackIndex < dedupedImages.length) {
            if (totalSlides > 1) {
              mainSwiperRef.current?.slideToLoop(fallbackIndex);
            } else {
              mainSwiperRef.current?.slideTo(fallbackIndex);
            }
            thumbnailSwiperRef.current?.slideTo(fallbackIndex);
          }
        }
      }
    }, [
      selectedVariant,
      variants,
      variantImagesStartIndex,
      dedupedImages,
      totalSlides,
    ]);

    // Helper to pull YouTube ID and thumbnail
    const getYouTubeId = (url?: string | null) => {
      if (!url) return null;
      try {
        const u = new URL(url);
        if (u.hostname.includes("youtu.be")) return u.pathname.slice(1);
        if (u.hostname.includes("youtube.com")) return u.searchParams.get("v");
      } catch {
        // fallback simple regex
        const m = url.match(/(?:v=|youtu\.be\/)([\w-]{11})/);
        return m ? m[1] : null;
      }
      return null;
    };

    const youTubeId = getYouTubeId(video?.url ?? null);
    const hasVideo = Boolean(video?.url);
    const videoUrl = video?.url ?? null;
    const videoPoster =
      videoPosterState.videoUrl === videoUrl
        ? videoPosterState.poster
        : null;

    useEffect(() => {
      if (!hasVideo || video?.type !== "self_hosted" || !videoUrl) {
        return;
      }

      const videoEl = document.createElement("video");
      videoEl.crossOrigin = "anonymous";
      videoEl.muted = true;
      videoEl.playsInline = true;
      videoEl.preload = "metadata";
      videoEl.src = videoUrl;

      const captureFrame = () => {
        try {
          const canvas = document.createElement("canvas");
          canvas.width = videoEl.videoWidth || 320;
          canvas.height = videoEl.videoHeight || 180;
          const ctx = canvas.getContext("2d");
          if (!ctx) return;
          ctx.drawImage(videoEl, 0, 0, canvas.width, canvas.height);
          setVideoPosterState({
            videoUrl,
            poster: canvas.toDataURL("image/jpeg", 0.8),
          });
        } catch {
          setVideoPosterState({
            videoUrl,
            poster: null,
          });
        }
      };

      const handleLoadedData = () => {
        if (videoEl.readyState >= 2) {
          if (videoEl.duration && videoEl.duration > 0.1) {
            videoEl.currentTime = 0.1;
          } else {
            captureFrame();
          }
        }
      };

      videoEl.addEventListener("loadeddata", handleLoadedData);
      videoEl.addEventListener("seeked", captureFrame);
      videoEl.addEventListener("error", () =>
        setVideoPosterState({
          videoUrl,
          poster: null,
        })
      );

      videoEl.load();

      return () => {
        videoEl.removeEventListener("loadeddata", handleLoadedData);
        videoEl.removeEventListener("seeked", captureFrame);
        videoEl.removeAttribute("src");
        videoEl.load();
      };
    }, [hasVideo, video?.type, videoUrl]);

    const showBottomSection = dedupedImages.length > 1 || hasVideo;

    if (isLoading) {
      return <ProductImgSectionSkeleton isVertical={isVertical} />;
    }

    return (
      <div
        className={`w-full h-full flex gap-4 ${isVertical ? "" : "flex-col"}`}
      >
        <div
          className={`w-full cursor-zoom-in ${isVertical ? "order-2" : "order-1"} relative`}
          onMouseMove={(e) => {
            const rect = e.currentTarget.getBoundingClientRect();
            const x = ((e.clientX - rect.left) / rect.width) * 100;
            const y = ((e.clientY - rect.top) / rect.height) * 100;
            setZoomPosition({ x, y });
          }}
          onMouseEnter={() => setIsHover(true)}
          onMouseLeave={() => setIsHover(false)}
        >
          {/* Swiper for Main Image */}
            <Swiper
              spaceBetween={10}
              slidesPerView={1}
              onSlideChange={(swiper) => {
                const nextIndex =
                  totalSlides > 1 ? swiper.realIndex : swiper.activeIndex;
                setActiveIndex(nextIndex);
                thumbnailSwiperRef.current?.slideTo(nextIndex);
              }}
              onSwiper={(swiper) => (mainSwiperRef.current = swiper)}
              modules={[Navigation, Pagination, Mousewheel, Autoplay]}
              className="mb-4"
              mousewheel
              loop={totalSlides > 1}
              autoplay={
                totalSlides > 1
                  ? {
                      delay: 2500,
                      disableOnInteraction: false,
                      pauseOnMouseEnter: true,
                    }
                  : false
              }
            >
            {dedupedImages.map((image, index) => (
              <SwiperSlide key={index}>
                <div className="h-[40vh] md:h-[60vh] w-full flex justify-center items-center bg-gray-100 dark:bg-gray-950 rounded-lg overflow-hidden">
                  <GalleryImage
                    src={image || ""}
                    alt={`Main Image ${index + 1}`}
                    className="w-full h-[40vh] md:h-[60vh] object-contain cursor-zoom-in"
                    onClick={() => setLightboxIndex(index)}
                  />
                </div>
              </SwiperSlide>
            ))}

            {/* Video Slide (appended as last slide) */}
            {hasVideo && (
              <SwiperSlide key="video">
                <div className="h-[40vh] md:h-[60vh] w-full flex justify-center items-center bg-black rounded-lg overflow-hidden">
                  {video?.type === "youtube" && youTubeId ? (
                    <iframe
                      title="product-video"
                      src={`https://www.youtube.com/embed/${youTubeId}?rel=0&showinfo=0`}
                      allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture"
                      allowFullScreen
                      className="w-full h-[40vh] md:h-[60vh]"
                    />
                  ) : (
                    <video
                      controls
                      src={video?.url ?? undefined}
                      className="w-full h-[40vh] md:h-[60vh] object-contain bg-black"
                    />
                  )}
                </div>
              </SwiperSlide>
            )}
          </Swiper>

          {/* Zoom Window Outside the Main Image */}
          {isHover && activeIndex < dedupedImages.length && (
            <div
              className="absolute top-0 -right-[10vw] md:-right-[20vw] w-[20vw] h-[20vw] border border-gray-300 rounded-lg overflow-hidden bg-gray-100 dark:border-default-200 dark:bg-gray-950 z-50"
              style={{ boxShadow: "0 4px 12px rgba(0,0,0,0.15)" }}
            >
              <img
                src={dedupedImages[activeIndex]}
                alt={`Zoomed Image ${activeIndex + 1}`}
                className="absolute w-full h-full object-contain"
                style={{
                  transform: `translate(-${zoomPosition.x}%, -${zoomPosition.y}%) scale(2)`,
                  transformOrigin: "top left",
                }}
              />
            </div>
          )}
        </div>

        <div
          className={`w-full cursor-grab ${isVertical ? "order-1" : "order-2"}`}
        >
          {/* Swiper for Thumbnails */}
          {showBottomSection && (
            <Swiper
              direction={isVertical ? "vertical" : "horizontal"}
              spaceBetween={10}
              onSwiper={(swiper) => (thumbnailSwiperRef.current = swiper)}
              modules={[Mousewheel]}
              mousewheel
              className={`my-swiper ${
                isVertical ? "h-[40vh] md:h-[60vh] w-28" : ""
              }`}
              breakpoints={{
                320: { slidesPerView: 3.5 },
                768: {
                  slidesPerView: 7.5,
                },
                1024: {
                  slidesPerView: isVertical ? 4.5 : 7.5,
                },
              }}
            >
              {dedupedImages.map((image, index) => (
                <SwiperSlide
                  key={index}
                  onClick={() => {
                    setActiveIndex(index);
                    if (totalSlides > 1) {
                      mainSwiperRef.current?.slideToLoop(index);
                    } else {
                      mainSwiperRef.current?.slideTo(index);
                    }
                  }}
                >
                  <div
                    className={`h-16 ${
                      isVertical ? "md:h-28" : "md:h-20"
                    } w-full object-contain rounded-lg flex justify-center items-center bg-gray-100 dark:bg-gray-950 active:scale-95 transition-transform duration-100 dark:border-default-100 ${
                      activeIndex === index
                        ? "border-primary dark:border-default-400"
                        : "border-gray-300"
                    } border`}
                  >
                    <GalleryImage
                      src={image || ""}
                      alt={`Thumbnail ${index + 1}`}
                      className="w-full h-full rounded-lg object-contain object-center p-2"
                    />
                  </div>
                </SwiperSlide>
              ))}

              {/* Video thumbnail */}
              {hasVideo && (
                <SwiperSlide
                  key="video-thumb"
                  onClick={() => {
                    const targetIndex = dedupedImages.length; // last slide index
                    setActiveIndex(targetIndex);
                    if (totalSlides > 1) {
                      mainSwiperRef.current?.slideToLoop(targetIndex);
                    } else {
                      mainSwiperRef.current?.slideTo(targetIndex);
                    }
                  }}
                >
                  <div
                    className={`h-16 ${
                      isVertical ? "md:h-28" : "md:h-20"
                    } w-full rounded-lg flex justify-center items-center bg-gray-900 dark:bg-gray-950 relative active:scale-95 transition-transform duration-100 border ${
                      activeIndex === dedupedImages.length
                        ? "border-primary dark:border-default-400"
                        : "border-gray-300 dark:border-default-100"
                    }`}
                  >
                    {/* Use YouTube thumbnail when possible */}
                    {video?.type === "youtube" && youTubeId ? (
                      <img
                        src={`https://img.youtube.com/vi/${youTubeId}/hqdefault.jpg`}
                        alt="video thumbnail"
                        className="w-full h-full rounded-lg object-cover"
                      />
                    ) : videoPoster ? (
                      <img
                        src={videoPoster || ""}
                        alt="video thumbnail"
                        className="w-full h-full rounded-lg object-cover"
                      />
                    ) : dedupedImages[0] ? (
                      <img
                        src={dedupedImages[0]}
                        alt="video thumbnail fallback"
                        className="w-full h-full rounded-lg object-contain object-center p-2 opacity-70"
                      />
                    ) : (
                      <div className="w-full h-full flex items-center justify-center text-white text-xs">
                        Video
                      </div>
                    )}

                    {/* Play overlay */}
                    <div className="absolute inset-0 flex items-center justify-center pointer-events-none">
                      <svg
                        width="48"
                        height="48"
                        viewBox="0 0 24 24"
                        fill="none"
                        xmlns="http://www.w3.org/2000/svg"
                      >
                        <circle cx="12" cy="12" r="12" fill="rgba(0,0,0,0.6)" />
                        <path d="M10 8L16 12L10 16V8Z" fill="#fff" />
                      </svg>
                    </div>
                  </div>
                </SwiperSlide>
              )}
            </Swiper>
          )}
        </div>
        {dedupedImages.length > 0 && lightboxIndex !== null && (
          <Lightbox
            open={lightboxIndex !== null}
            index={lightboxIndex}
            plugins={[Thumbnails]}
            close={() => setLightboxIndex(null)}
            slides={dedupedImages.map((src) => ({ src }))}
            thumbnails={{
              position: "bottom",
              width: 100,
              height: 70,
              borderRadius: 6,
              gap: 8,
            }}
          />
        )}
      </div>
    );
  }
);

ProductImgSection.displayName = "ProductImgSection";

export default ProductImgSection;
