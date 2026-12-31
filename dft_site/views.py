from django.http import HttpResponse
from django.shortcuts import redirect
from django.urls import reverse

from home.models import WebsiteImages


def favicon(request):
    return redirect(WebsiteImages.for_request(request).favicon_url)


def robots_txt(request):
    sitemap_url = request.build_absolute_uri(reverse("wagtail_sitemap"))
    content = "\n".join(
        [
            "User-agent: *",
            "Allow: /",
            "Disallow: /admin/",
            "Disallow: /django-admin/",
            f"Sitemap: {sitemap_url}",
            "",
        ]
    )
    return HttpResponse(content, content_type="text/plain; charset=utf-8")
