using AutoMapper;
using EcoCast.Application.Features.Podcasts.DTOs;
using EcoCast.Application.Features.Episodes.DTOs;
using EcoCast.Domain.Entities;

namespace EcoCast.Application.Common.Mappings;

public sealed class MappingProfile : AutoMapper.Profile
{
	public MappingProfile()
	{
		CreateMap<Podcast, PodcastResponse>();
		CreateMap<Episode, EpisodeResponse>();
	}
}
