using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace Shopify.Api.Fillters
{
    public class ProductIdValidation : IAsyncActionFilter
    {
        public async Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
        {

            if(!context.ActionArguments.TryGetValue("Id",out var value)
                
                || value is not int Id || Id<=0)
            {
                context.Result = new BadRequestObjectResult("Product ID must be a positive integer.");
                return;
            }
            await next();

                

        }
    }
}
